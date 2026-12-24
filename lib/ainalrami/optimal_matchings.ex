defmodule Ainalrami.OptimalMatchings do
  @moduledoc """
  Every maximum-weight perfect matching of a dense graph, found by solving
  the graph once.

  `solve/2` returns one of them and the TIGHT edges: the edges of reduced cost
  0 under an optimal dual solution. Complementary slackness says that no
  maximum-weight perfect matching uses any other edge, so a question about all
  of them in a graph of thousands of edges is one about a handful of edges.
  `open/2` and the functions after it answer such questions one after the other,
  each time keeping only the matchings that agree with the answer.

  ## Solving on a few edges

  `Ainalrami.WeightedMatching` is given only some of the edges. To know which, half
  of the vertices are solved first, in the same way: every other vertex of the
  first half with the one half the graph further on, which is where a Swiss bracket
  pairs. That prices those vertices, and from them the others; every vertex then
  starts with the edges of least reduced cost at these prices. The matcher's
  answer comes with duals, and one pass over ALL edges looks for one whose
  reduced cost is negative. The worst of those are
  added and the matcher carries on from the duals it had. When no edge is left
  the duals are feasible for the whole graph and tight on the matching - the
  certificate of optimality in the whole graph (the same linear program, the
  same blossoms), whichever edges were tried. Which edges are tried first
  therefore changes the time and never the answer.

  Only perfect matchings are wanted, and all of them have the same number of
  edges, so every weight is raised by the same amount first, enough that one
  more edge outweighs everything else.
  """

  alias Ainalrami.CardinalityMatching
  alias Ainalrami.WeightedMatching

  # A graph this small is solved on all its edges at once.
  @whole_max 40
  # Edges per vertex to start with, and how many of the worst are added per
  # vertex and pass.
  @start 24
  @add 4

  @doc """
  `rows` is a list with, for each vertex `i` of `0..n-1`, its edges to later
  vertices as `[{j, weight}]`, `j` ascending, weights non-negative integers.

  `{:ok, %{n:, mate:, tight:}}` - `mate` one maximum-weight perfect matching
  (both ends of every pair), `tight` a tuple with every vertex's tight edges as
  `[{neighbour, weight}]`, neighbours ascending - or `:none` when the graph has
  no perfect matching. `start` is the number of edges per vertex tried first; it
  changes the time, never the answer.
  """
  def solve(n, rows, start \\ @start) when is_integer(n) and rem(n, 2) == 0 do
    top = Enum.reduce(rows, 0, fn row, acc -> Enum.reduce(row, acc, &max(elem(&1, 1), &2)) end)
    # K edges weigh at least K * raise; fewer weigh less than that.
    raise_by = top * div(n, 2) + 1

    # Doubled, as the matcher keeps them.
    full = both_lists(n, rows, &(2 * (&1 + raise_by)))
    {state, tight} = optimum(n, full, top + raise_by, start)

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

  # The matcher's state, optimal for the whole graph, and the graph's tight edges.
  defp optimum(n, full, ceiling, _start) when n <= @whole_max do
    some =
      for i <- 0..(n - 1)//1, {j, w2} <- elem(full, i), i < j, into: %{}, do: {{i, j}, w2}

    state =
      n
      |> WeightedMatching.new([], adjacency: both_ways(n, some), max_weight: ceiling)
      |> run()

    price(n, full, some, state, ceiling)
  end

  defp optimum(n, full, ceiling, start) do
    y = first_duals(n, full, ceiling, start)

    some =
      for i <- 0..(n - 1)//1,
          {j, w2} <- cheapest(elem(full, i), i, y, div(n, 2), start),
          into: %{} do
        {if(i < j, do: {i, j}, else: {j, i}), w2}
      end

    dual = y |> Tuple.to_list() |> Enum.with_index() |> Map.new(fn {y, v} -> {v, y} end)
    price(n, full, some, resume(n, some, %{}, cover(some, dual), ceiling), ceiling)
  end

  # Duals to start from: those of a graph on half of the vertices, and for the
  # others the least that covers their edges to that half.
  defp first_duals(n, full, ceiling, start) do
    half = div(n, 2)
    sample = Enum.to_list(0..(half - 1)//2) ++ Enum.to_list(half..(n - 1)//2)
    number = sample |> Enum.with_index() |> Map.new()

    part =
      List.to_tuple(
        for v <- sample do
          for {u, w2} <- elem(full, v), k = Map.get(number, u), do: {k, w2}
        end
      )

    {state, _tight} = optimum(length(sample), part, ceiling, start)
    solved = WeightedMatching.vertex_duals(state)
    known = Map.new(number, fn {v, k} -> {v, Map.fetch!(solved, k)} end)

    List.to_tuple(
      for v <- 0..(n - 1)//1 do
        with nil <- Map.get(known, v) do
          Enum.reduce(elem(full, v), 0, fn {u, w2}, acc ->
            case known do
              %{^u => y} when w2 - y > acc -> w2 - y
              _ -> acc
            end
          end)
        end
      end
    )
  end

  # Among equals the one nearest to half the graph away first: where many weigh
  # the same, everybody's first choices would otherwise be the same few vertices.
  defp cheapest(row, i, y, half, start) do
    own = elem(y, i)

    row
    |> Enum.map(fn {j, w2} -> {own + elem(y, j) - w2, abs(abs(i - j) - half), j, w2} end)
    |> Enum.sort()
    |> Enum.take(start)
    |> Enum.map(fn {_cost, _off, j, w2} -> {j, w2} end)
  end

  # Raised at one end of every edge they do not cover.
  defp cover(edges, dual) do
    Enum.reduce(edges, dual, fn {{i, j}, w2}, dual ->
      short = w2 - :erlang.map_get(i, dual) - :erlang.map_get(j, dual)
      if short > 0, do: %{dual | i => :erlang.map_get(i, dual) + short}, else: dual
    end)
  end

  defp run(state), do: state |> WeightedMatching.solve() |> elem(0)

  # The matcher on the edges `some`, from a matching and duals tight on it.
  defp resume(n, some, mate, dual, ceiling) do
    n
    |> WeightedMatching.new([], adjacency: both_ways(n, some), max_weight: ceiling)
    |> WeightedMatching.install(mate, dual)
    |> run()
  end

  # One pass over all edges against the duals. Without a breach the state is
  # optimal for the whole graph, and the edges of reduced cost 0 are its tight
  # ones; otherwise the worst are added and the matcher goes on.
  defp price(n, full, some, state, ceiling) do
    y = List.to_tuple(for v <- 0..(n - 1)//1, do: Map.fetch!(state.dual, v))
    %{anc: anc} = blossoms(state)

    {breaches, tight} = scan(n - 1, full, y, anc, [], [])

    if breaches == [] do
      {state, tight}
    else
      new = worst(breaches, div(n, 2))
      some = Map.merge(some, new)
      # Flat duals (`vertex_duals/1`): feasible without the blossoms, and
      # raised at one end of each new edge until they cover it.
      dual = cover(new, WeightedMatching.vertex_duals(state))

      mate =
        Map.filter(state.mate, fn {u, v} ->
          key = if u < v, do: {u, v}, else: {v, u}

          :erlang.map_get(u, dual) + :erlang.map_get(v, dual) == :erlang.map_get(key, some)
        end)

      price(n, full, some, resume(n, some, mate, dual, ceiling), ceiling)
    end
  end

  defp blossoms(%{parent_of: parents}) when map_size(parents) == 0, do: %{anc: %{}}
  defp blossoms(state), do: WeightedMatching.enclosing_duals(state)

  defp scan(-1, _full, _y, _anc, breaches, tight), do: {breaches, tight}

  defp scan(i, full, y, anc, breaches, tight) do
    {breaches, tight} = scan_row(elem(full, i), i, elem(y, i), y, anc, breaches, tight)
    scan(i - 1, full, y, anc, breaches, tight)
  end

  defp scan_row([], _i, _yi, _y, _anc, breaches, tight), do: {breaches, tight}

  # Every edge once, at its lower end.
  defp scan_row([{j, _} | row], i, yi, y, anc, breaches, tight) when j < i,
    do: scan_row(row, i, yi, y, anc, breaches, tight)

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

  # The worst breaches at each vertex, as `%{{i, j} => weight}`; among equals as in
  # `cheapest/5`.
  defp worst(breaches, half) do
    breaches
    |> Enum.map(fn {s, i, j, w2} -> {s, abs(j - i - half), i, j, w2} end)
    |> Enum.sort()
    |> Enum.reduce({%{}, %{}}, fn {_s, _off, i, j, w2}, {new, taken} ->
      a = Map.get(taken, i, 0)
      b = Map.get(taken, j, 0)

      if a < @add or b < @add,
        do: {Map.put(new, {i, j}, w2), taken |> Map.put(i, a + 1) |> Map.put(j, b + 1)},
        else: {new, taken}
    end)
    |> elem(0)
  end

  defp both_lists(n, rows, weight) do
    rows
    |> Enum.with_index()
    |> Enum.reduce(:erlang.make_tuple(n, []), fn {row, i}, acc ->
      Enum.reduce(row, acc, fn {j, w}, acc ->
        w2 = weight.(w)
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

  # ------------------------------------------------------ choosing among them

  @doc """
  All the maximum-weight perfect matchings of the graph (arguments as
  `solve/2`), to choose from step by step with `settle/2`, `only/2` and
  `prefer/2`. `:none` when there is no perfect matching.

  A choice is `%{mate:, near:}`: `mate` is one of the matchings left, `near` the
  tight edges of the vertices whose partner is not known yet, as
  `%{vertex => %{neighbour => weight}}`. Every other vertex has the partner `mate`
  gives it in all the matchings left.
  """
  def open(n, rows) do
    with {:ok, %{mate: mate, tight: tight}} <- solve(n, rows) do
      near = Map.new(0..(n - 1)//1, fn v -> {v, Map.new(elem(tight, v))} end)
      {:ok, strip(near, mate)}
    end
  end

  @doc """
  Of the matchings left, those that give `v` the lowest numbered partner any of
  them does.

  A partner comes into question only over a tight edge. Which of those are in some
  perfect matching is one search for all of them: take `v` out and see who can be
  left over in place of the partner it had. Such a matching is a best one if it
  weighs what the others do, which it always does without blossoms in the dual
  solution; if it weighs less, the graph is solved once more with a little extra
  on `v`'s edges, most on the one to the lowest number.
  """
  def settle(%{near: near, mate: mate} = choice, v) do
    case near do
      %{^v => row} ->
        own = Map.fetch!(mate, v)

        case row |> Map.keys() |> Enum.filter(&(&1 < own)) |> Enum.sort() do
          [] -> fix(choice, v, own, mate)
          lower -> first_partner(lower, choice, v, own)
        end

      _ ->
        choice
    end
  end

  defp first_partner(lower, %{near: near, mate: mate} = choice, v, own) do
    held = Map.drop(mate, [v, own])
    adj = fn x -> near |> Map.fetch!(x) |> Map.keys() end
    {free, links} = CardinalityMatching.exposed_instead(adj, held, own, MapSet.new([v]))

    case Enum.filter(lower, &MapSet.member?(free, &1)) do
      [] ->
        fix(choice, v, own, mate)

      [u | _] = candidates ->
        paired = held |> CardinalityMatching.expose(u, links) |> Map.put(v, u) |> Map.put(u, v)

        if as_heavy?(near, paired, mate),
          do: fix(choice, v, u, paired),
          else: solve_for(choice, v, candidates ++ [own])
    end
  end

  # `settle/2` by solving, `candidates` in the order wanted and the last of them the
  # partner `v` has: somebody lower or, if none will do, no change. What `v`'s edges
  # get on top decides nothing once `v` has left, so the edges kept keep the
  # weights they had.
  defp solve_for(%{near: near, mate: mate}, v, candidates) do
    extra = candidates |> Enum.reverse() |> Enum.with_index(1) |> Map.new()
    span = map_size(extra) + 1

    weighed =
      Map.new(near, fn {x, row} ->
        {x,
         Map.new(row, fn {y, w} ->
           more =
             if x == v,
               do: Map.get(extra, y, 0),
               else: if(y == v, do: Map.get(extra, x, 0), else: 0)

           {y, w * span + more}
         end)}
      end)

    {:ok, paired, tight} = solve_part(weighed)
    kept = Map.new(tight, fn {x, row} -> {x, Map.take(Map.fetch!(near, x), Map.keys(row))} end)
    fix(%{near: kept}, v, Map.fetch!(paired, v), Map.merge(mate, paired))
  end

  @doc """
  Of the matchings left, those whose undecided pairs all pass `keep?`, asked with
  the lower number first; `:no` when that cannot be shown to leave any.
  """
  def only(%{near: near, mate: mate} = choice, keep?) do
    kept_near =
      Map.new(near, fn {v, row} ->
        {v, Map.filter(row, fn {u, _} -> if(v < u, do: keep?.(v, u), else: keep?.(u, v)) end)}
      end)

    kept =
      for {v, row} <- kept_near,
          u = Map.fetch!(mate, v),
          is_map_key(row, u),
          into: %{},
          do: {v, u}

    adj = fn v -> kept_near |> Map.fetch!(v) |> Map.keys() end

    paired =
      near
      |> Map.keys()
      |> Enum.sort()
      |> Enum.reduce_while(kept, fn v, kept ->
        if is_map_key(kept, v) do
          {:cont, kept}
        else
          case CardinalityMatching.augment_from(adj, kept, v, MapSet.new()) do
            {:ok, kept} -> {:cont, kept}
            :none -> {:halt, :no}
          end
        end
      end)

    if paired != :no and as_heavy?(choice.near, paired, mate),
      do: {:ok, strip(kept_near, Map.merge(mate, paired))},
      else: :no
  end

  @doc """
  Of the matchings left, those with the largest sum of `value` over their
  undecided pairs: a non-negative integer, asked with the lower number first.
  """
  def prefer(%{near: near, mate: mate} = choice, value) do
    if near == %{} do
      choice
    else
      near =
        Map.new(near, fn {v, row} ->
          {v, Map.new(row, fn {u, w} -> {u, {w, value.(min(v, u), max(v, u))}} end)}
        end)

      top =
        Enum.reduce(near, 0, fn {_, row}, acc ->
          Enum.reduce(row, acc, fn {_, {_, x}}, acc -> max(acc, x) end)
        end)

      span = top * div(map_size(near), 2) + 1

      near =
        Map.new(near, fn {v, row} ->
          {v, Map.new(row, fn {u, {w, x}} -> {u, w * span + x} end)}
        end)

      {:ok, paired, tight} = solve_part(near)
      strip(tight, Map.merge(mate, paired))
    end
  end

  # `solve/2` on the graph `near`: `{:ok, mate, tight}` in its own numbers.
  defp solve_part(near) do
    names = near |> Map.keys() |> Enum.sort()
    number = names |> Enum.with_index() |> Map.new()
    name = List.to_tuple(names)

    least =
      Enum.reduce(near, nil, fn {_, row}, acc -> Enum.reduce(row, acc, &min(elem(&1, 1), &2)) end)

    rows =
      for v <- names do
        for({u, w} <- Map.fetch!(near, v), u > v, do: {Map.fetch!(number, u), w - least})
        |> Enum.sort()
      end

    with {:ok, %{mate: mate, tight: tight}} <- solve(map_size(near), rows) do
      mate = Map.new(mate, fn {i, j} -> {elem(name, i), elem(name, j)} end)

      tight =
        Map.new(names, fn v ->
          row = elem(tight, Map.fetch!(number, v))
          {v, Map.new(row, fn {j, w} -> {elem(name, j), w + least} end)}
        end)

      {:ok, mate, tight}
    end
  end

  defp fix(%{near: near}, v, u, mate), do: near |> without(v) |> without(u) |> strip(mate)

  # A vertex with one tight edge is paired along it in every matching left, and
  # without the two others may have one left. What remains is undecided.
  defp strip(near, mate) do
    near = strip_from(near, for({v, row} <- near, map_size(row) == 1, do: v))
    %{near: near, mate: mate}
  end

  defp strip_from(near, []), do: near

  defp strip_from(near, [v | queue]) do
    case near do
      %{^v => row} when map_size(row) == 1 ->
        [u] = Map.keys(row)
        others = near |> Map.fetch!(u) |> Map.delete(v) |> Map.keys()
        near = near |> without(v) |> without(u)
        strip_from(near, for(x <- others, map_size(Map.fetch!(near, x)) == 1, do: x) ++ queue)

      _ ->
        strip_from(near, queue)
    end
  end

  defp without(near, v) do
    {row, near} = Map.pop!(near, v)

    Enum.reduce(row, near, fn {u, _}, near ->
      %{near | u => Map.delete(Map.fetch!(near, u), v)}
    end)
  end

  # Whether the pairs of the vertices in `near` weigh the same in both matchings.
  # Each pair is counted twice.
  defp as_heavy?(near, one, other) do
    Enum.reduce(near, 0, fn {v, row}, acc ->
      case {Map.fetch!(one, v), Map.fetch!(other, v)} do
        {u, u} -> acc
        {a, b} -> acc + Map.fetch!(row, a) - Map.fetch!(row, b)
      end
    end) == 0
  end
end
