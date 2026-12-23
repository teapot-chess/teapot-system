defmodule Ainalrami.OptimalMatchings do
  @moduledoc """
  Every maximum-weight perfect matching of a dense graph, found by solving
  the graph once.

  `solve/2` returns one of them and the TIGHT edges: the edges of reduced cost
  0 under an optimal dual solution. Complementary slackness says that no
  maximum-weight perfect matching uses any other edge, so what looks like a
  question about a graph of thousands of edges is one about a handful.
  `resolve/2` takes that handful apart into the pairs every such matching makes
  and, for the rest, small independent groups with all their best matchings
  listed.

  ## Solving on a few edges

  `Ainalrami.WeightedMatching` is given only some of the edges: for every
  vertex its heaviest ones and those to the vertices half the graph away, which
  is where a Swiss bracket pairs. Its answer comes with duals, and one pass over
  ALL edges looks for one whose reduced cost is negative. The worst of those are
  added and the matcher carries on from the duals it had. When no edge is left
  the duals are feasible for the whole graph and tight on the matching - the
  certificate of optimality in the whole graph (the same linear program, the
  same blossoms), whichever edges were tried. Which edges are tried first
  therefore changes the time and never the answer.

  Only perfect matchings are wanted, and all of them have the same number of
  edges, so every weight is raised by the same amount first, enough that one
  more edge outweighs everything else.
  """

  alias Ainalrami.WeightedMatching

  # A graph this small is solved on all its edges at once.
  @whole_max 40
  # Edges per vertex to start with, of each of the two kinds, and how many of
  # the worst are added per vertex and round.
  @start 5
  @add 3

  @doc """
  `rows` is a list with, for each vertex `i` of `0..n-1`, its edges to later
  vertices as `[{j, weight}]`, `j` ascending, weights non-negative integers.

  `{:ok, %{n:, mate:, tight:}}` - `mate` one maximum-weight perfect matching
  (both ends of every pair), `tight` a tuple with every vertex's tight edges as
  `[{neighbour, weight}]`, neighbours ascending - or `:none` when the graph has
  no perfect matching.
  """
  def solve(n, rows) when is_integer(n) and rem(n, 2) == 0 do
    top = Enum.reduce(rows, 0, fn row, acc -> Enum.reduce(row, acc, &max(elem(&1, 1), &2)) end)
    # K edges weigh at least K * raise; fewer weigh less than that.
    raise_by = top * div(n, 2) + 1

    # Doubled, as the matcher keeps them.
    rows =
      Enum.map(rows, fn row -> Enum.map(row, fn {j, w} -> {j, 2 * (w + raise_by)} end) end)

    ceiling = top + raise_by
    some = if n <= @whole_max, do: all_edges(rows), else: first_edges(n, rows)

    state =
      n
      |> WeightedMatching.new([], adjacency: both_ways(n, some), max_weight: ceiling)
      |> run()

    {state, tight} = price(n, rows, some, state, ceiling)

    if map_size(state.mate) == n do
      tight =
        Enum.reduce(tight, :erlang.make_tuple(n, []), fn {i, j, w2}, acc ->
          w = div(w2, 2) - raise_by
          acc = put_elem(acc, i, [{j, w} | elem(acc, i)])
          put_elem(acc, j, [{i, w} | elem(acc, j)])
        end)

      sorted = tight |> Tuple.to_list() |> Enum.map(&Enum.sort/1) |> List.to_tuple()
      {:ok, %{n: n, mate: state.mate, tight: sorted}}
    else
      :none
    end
  end

  defp run(state), do: state |> WeightedMatching.solve() |> elem(0)

  # One pass over all edges against the duals. Without a breach the state is
  # optimal for the whole graph, and the edges of reduced cost 0 are its tight
  # ones; otherwise the worst are added and the matcher goes on.
  defp price(n, rows, some, state, ceiling) do
    y = List.to_tuple(for v <- 0..(n - 1)//1, do: Map.fetch!(state.dual, v))
    %{anc: anc} = blossoms(state)

    {breaches, tight} = scan(rows, 0, y, anc, [], [])

    if breaches == [] do
      {state, tight}
    else
      new = worst(breaches)
      some = Map.merge(some, new)
      # Flat duals (`vertex_duals/1`): feasible without the blossoms, and
      # raised at one end of each new edge until they cover it.
      flat = WeightedMatching.vertex_duals(state)

      dual =
        Enum.reduce(new, flat, fn {{i, j}, w2}, dual ->
          short = w2 - :erlang.map_get(i, dual) - :erlang.map_get(j, dual)
          if short > 0, do: %{dual | i => :erlang.map_get(i, dual) + short}, else: dual
        end)

      mate =
        Map.filter(state.mate, fn {u, v} ->
          key = if u < v, do: {u, v}, else: {v, u}

          :erlang.map_get(u, dual) + :erlang.map_get(v, dual) == :erlang.map_get(key, some)
        end)

      state =
        n
        |> WeightedMatching.new([], adjacency: both_ways(n, some), max_weight: ceiling)
        |> WeightedMatching.install(mate, dual)
        |> run()

      price(n, rows, some, state, ceiling)
    end
  end

  defp blossoms(%{parent_of: parents}) when map_size(parents) == 0, do: %{anc: %{}}
  defp blossoms(state), do: WeightedMatching.enclosing_duals(state)

  defp scan([], _i, _y, _anc, breaches, tight), do: {breaches, tight}

  defp scan([row | rows], i, y, anc, breaches, tight) do
    {breaches, tight} = scan_row(row, i, elem(y, i), y, anc, breaches, tight)
    scan(rows, i + 1, y, anc, breaches, tight)
  end

  defp scan_row([], _i, _yi, _y, _anc, breaches, tight), do: {breaches, tight}

  defp scan_row([{j, w2} | row], i, yi, y, anc, breaches, tight) do
    case yi + elem(y, j) - w2 do
      slack when slack > 0 ->
        scan_row(row, i, yi, y, anc, breaches, tight)

      slack ->
        # A blossom around both ends adds its dual.
        case slack + WeightedMatching.shared_dual(anc, i, j) do
          0 -> scan_row(row, i, yi, y, anc, breaches, [{i, j, w2} | tight])
          s when s > 0 -> scan_row(row, i, yi, y, anc, breaches, tight)
          s -> scan_row(row, i, yi, y, anc, [{s, i, j, w2} | breaches], tight)
        end
    end
  end

  # The worst breaches at each vertex, as `%{{i, j} => weight}`.
  defp worst(breaches) do
    breaches
    |> Enum.sort()
    |> Enum.reduce({%{}, %{}}, fn {_s, i, j, w2}, {new, taken} ->
      a = Map.get(taken, i, 0)
      b = Map.get(taken, j, 0)

      if a < @add or b < @add,
        do: {Map.put(new, {i, j}, w2), taken |> Map.put(i, a + 1) |> Map.put(j, b + 1)},
        else: {new, taken}
    end)
    |> elem(0)
  end

  defp all_edges(rows) do
    for {row, i} <- Enum.with_index(rows), {j, w2} <- row, into: %{}, do: {{i, j}, w2}
  end

  defp first_edges(n, rows) do
    half = div(n, 2)
    full = both_lists(n, rows)

    for i <- 0..(n - 1)//1,
        row = elem(full, i),
        {j, w2} <-
          (row |> Enum.sort_by(&(-elem(&1, 1))) |> Enum.take(@start)) ++
            (row |> Enum.sort_by(&abs(abs(i - elem(&1, 0)) - half)) |> Enum.take(@start)),
        into: %{},
        do: {if(i < j, do: {i, j}, else: {j, i}), w2}
  end

  defp both_lists(n, rows) do
    rows
    |> Enum.with_index()
    |> Enum.reduce(:erlang.make_tuple(n, []), fn {row, i}, acc ->
      Enum.reduce(row, acc, fn {j, w2}, acc ->
        acc = put_elem(acc, i, [{j, w2} | elem(acc, i)])
        put_elem(acc, j, [{i, w2} | elem(acc, j)])
      end)
    end)
  end

  defp both_ways(n, edges) do
    edges
    |> Enum.reduce(:erlang.make_tuple(n, []), fn {{i, j}, w2}, acc ->
      acc = put_elem(acc, i, [{j, w2} | elem(acc, i)])
      put_elem(acc, j, [{i, w2} | elem(acc, j)])
    end)
    |> Tuple.to_list()
    |> Enum.with_index()
    |> Map.new(fn {row, i} -> {i, Map.new(row)} end)
  end

  # ------------------------------------------------- all of them, by groups

  @doc """
  A solved graph (`solve/2`) taken apart: `{:ok, forced, groups}`.

  `forced` maps both ends of every pair that all maximum-weight perfect
  matchings make. Each group is a list of maps like it: every way its vertices
  can be paired in such a matching. The groups are independent - any choice from
  each, with the forced pairs, is a maximum-weight perfect matching, and all of
  them arise so.

  `{:many, forced, groups, left}` when the listing took more than `budget` steps:
  `left` holds the vertices of the groups not listed.

  A vertex with one tight edge is paired along it; without the two, others may
  have one left. What remains falls into connected groups. A perfect matching of
  the tight edges need not be a best one where the dual solution has blossoms, but
  a matching is a best one exactly when each group is paired as heavily as it can
  be: the best weight of the whole is the sum of the groups' best weights.
  """
  def resolve(%{n: n, tight: tight}, budget \\ 20_000) do
    near = Map.new(0..(n - 1)//1, fn v -> {v, Map.new(elem(tight, v))} end)
    {near, forced} = strip(near, for({v, row} <- near, map_size(row) == 1, do: v), %{})

    {listed, left, _budget} =
      near
      |> groups()
      |> Enum.sort_by(&length/1)
      |> Enum.reduce({[], [], budget}, fn group, {listed, left, budget} ->
        case list_best(near, group, budget) do
          {:ok, best, budget} -> {[best | listed], left, budget}
          :many -> {listed, group ++ left, budget}
        end
      end)

    {listed, forced} =
      Enum.reduce(listed, {[], forced}, fn
        [one], {listed, forced} -> {listed, Map.merge(forced, one)}
        several, {listed, forced} -> {[several | listed], forced}
      end)

    if left == [], do: {:ok, forced, listed}, else: {:many, forced, listed, Enum.sort(left)}
  end

  defp strip(near, [], forced), do: {near, forced}

  defp strip(near, [v | queue], forced) do
    case near do
      %{^v => row} when map_size(row) == 1 ->
        [u] = Map.keys(row)
        {others, near} = Map.pop!(near, u)
        others = Map.delete(others, v)
        near = Map.delete(near, v)

        {near, queue} =
          Enum.reduce(others, {near, queue}, fn {x, _}, {near, queue} ->
            row = Map.delete(Map.fetch!(near, x), u)
            near = Map.put(near, x, row)
            {near, if(map_size(row) == 1, do: [x | queue], else: queue)}
          end)

        strip(near, queue, forced |> Map.put(u, v) |> Map.put(v, u))

      _ ->
        strip(near, queue, forced)
    end
  end

  defp groups(near) when map_size(near) == 0, do: []

  defp groups(near) do
    {start, _} = :maps.next(:maps.iterator(near)) |> then(fn {v, row, _} -> {v, row} end)
    reached = reach([start], %{start => true}, near)
    [Map.keys(reached) | groups(Map.drop(near, Map.keys(reached)))]
  end

  defp reach([], seen, _near), do: seen

  defp reach([v | queue], seen, near) do
    {queue, seen} =
      Enum.reduce(Map.fetch!(near, v), {queue, seen}, fn {u, _}, {queue, seen} ->
        if is_map_key(seen, u), do: {queue, seen}, else: {[u | queue], Map.put(seen, u, true)}
      end)

    reach(queue, seen, near)
  end

  # Every heaviest perfect matching of one group: the vertex with the fewest
  # edges left is paired next, each way in turn.
  defp list_best(near, group, budget) do
    {best, list, budget} = extend(Map.take(near, group), %{}, 0, {nil, [], budget})
    if best == nil, do: raise("OptimalMatchings: a group without a perfect matching")
    {:ok, list, budget}
  catch
    :throw, :too_many -> :many
  end

  defp extend(near, pairs, w, {best, list, budget}) when map_size(near) == 0 do
    cond do
      best == nil or w > best -> {w, [pairs], budget}
      w == best -> {best, [pairs | list], budget}
      true -> {best, list, budget}
    end
  end

  defp extend(near, pairs, w, {best, list, budget}) do
    if budget <= 0, do: throw(:too_many)
    {v, row} = Enum.min_by(near, fn {v, row} -> {map_size(row), v} end)

    Enum.reduce(row, {best, list, budget - 1}, fn {u, wu}, acc ->
      rest = without(without(near, v), u)
      extend(rest, pairs |> Map.put(u, v) |> Map.put(v, u), w + wu, acc)
    end)
  end

  defp without(near, v) do
    {row, near} = Map.pop!(near, v)

    Enum.reduce(row, near, fn {u, _}, near ->
      %{near | u => Map.delete(Map.fetch!(near, u), v)}
    end)
  end
end
