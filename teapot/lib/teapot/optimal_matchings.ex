# Written by sync.exs from lib/ainalrami/optimal_matchings.ex of this repository.
# Change that file, not this one.

defmodule Teapot.OptimalMatchings do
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

  `Teapot.WeightedMatching` is given only some of the edges. To know which, a
  third of the vertices is solved first, in the same way: every third of the first
  half with the one half the graph further on, which is where a Swiss bracket pairs.
  That prices those vertices, and from them the others; every vertex then starts
  with the edges of least reduced cost at these prices. Two cheap steps follow:

    * the vertices of the first half bid for a partner (`bid/5`), which pairs most
      of them before the matcher has to;
    * where the edges chosen leave no perfect matching, those that are missing are
      added (`completed/6`). The matcher would find out only after moving the duals
      of a whole part of the graph as far as they go.

  The matcher's answer comes with duals, and one pass over ALL edges looks for one
  whose reduced cost is negative. The worst of those are added and the matcher
  carries on from the duals it had. When no edge is left
  the duals are feasible for the whole graph and tight on the matching - the
  certificate of optimality in the whole graph (the same linear program, the
  same blossoms), whichever edges were tried. Which edges are tried first, and
  where the matcher starts, therefore change the time and never the answer. The
  graphs solved on the way only give prices and are not checked at all.

  Only perfect matchings are wanted, and all of them have the same number of
  edges, so every weight is raised by the same amount first, enough that one
  more edge outweighs everything else.
  """

  alias Teapot.CardinalityMatching
  alias Teapot.WeightedMatching

  # A graph this small is solved on all its edges at once.
  @whole_max 40
  # Edges per vertex to start with: this many, one more for every `@start_per`
  # vertices, `@start_most` at most.
  @start_least 12
  @start_per 40
  @start_most 24
  # How many of the worst are added per vertex and pass.
  @add 4
  # The graph solved first has one vertex in this many.
  @step 3
  # Bids per vertex before the matcher takes over.
  @bids 2

  @doc """
  `rows` is a list with, for each vertex `i` of `0..n-1`, its edges to later
  vertices as `[{j, weight}]`, `j` ascending, weights non-negative integers.

  `{:ok, %{n:, mate:, tight:}}` - `mate` one maximum-weight perfect matching
  (both ends of every pair), `tight` a tuple with every vertex's tight edges as
  `[{neighbour, weight}]`, neighbours ascending - or `:none` when the graph has
  no perfect matching. `start` is the number of edges per vertex tried first, by
  default a number that suits `n`; it changes the time, never the answer.
  """
  def solve(n, rows, start \\ nil) when is_integer(n) and rem(n, 2) == 0 do
    top = Enum.reduce(rows, 0, fn row, acc -> Enum.reduce(row, acc, &max(elem(&1, 1), &2)) end)
    # K edges weigh at least K * raise; fewer weigh less than that.
    raise_by = top * div(n, 2) + 1

    start = start || min(@start_most, @start_least + div(n, @start_per))
    w = table(n, rows)
    {state, y, anc} = optimum(n, w, {top + raise_by, raise_by}, start, true)

    if map_size(state.mate) == n,
      do: {:ok, %{n: n, mate: state.mate, tight: tight_rows(n, w, y, anc)}},
      else: :none
  end

  # The matcher's state, its duals as a tuple and what the blossoms add to them
  # (`WeightedMatching.shared_dual/3`): with `exact?` optimal for the whole graph `w`.
  defp optimum(n, w, {ceiling, raise_by} = scale, _start, exact?) when n <= @whole_max do
    lists = List.to_tuple(for v <- 0..(n - 1)//1, do: edges(w, n, v))

    state =
      n
      |> WeightedMatching.new([], adjacency: raised(lists, 2 * raise_by), max_weight: ceiling)
      |> run()

    if exact?, do: price(n, w, lists, state, scale), else: {state, nil, nil}
  end

  defp optimum(n, w, scale, start, exact?) do
    y = first_duals(n, w, scale, start)
    lists = near_lists(for v <- 0..(n - 1)//1, do: cheapest(w, n, v, y, start))
    dual = y |> Tuple.to_list() |> Enum.with_index() |> Map.new(fn {y, v} -> {v, y} end)
    {mate, dual} = bid(n, lists, %{}, cover(lists, dual), -elem(scale, 1))
    {lists, mate, dual} = completed(n, w, lists, y, mate, dual)
    state = go_on(n, lists, mate, dual, scale)
    if exact?, do: price(n, w, lists, state, scale), else: {state, nil, nil}
  end

  # Duals to start from: those of a graph on some of the vertices, and for the
  # others the least that covers their edges to those, if the matcher allows it: raised
  # as the weights are, a dual is never negative.
  defp first_duals(n, w, scale, start) do
    half = div(n, 2)
    sample = Enum.to_list(0..(half - 1)//@step) ++ Enum.to_list(half..(n - 1)//@step)
    sample = if rem(length(sample), 2) == 0, do: sample, else: tl(sample)

    {state, _, _} = optimum(length(sample), part(w, sample, []), scale, start, false)
    solved = flat_duals(state, elem(scale, 1))
    known = sample |> Enum.with_index() |> Enum.map(fn {v, k} -> {v, Map.fetch!(solved, k)} end)
    List.to_tuple(covered(known, known, w, 0, n, -elem(scale, 1)))
  end

  # The table of the graph on the vertices in `sample`.
  defp part(_w, [], rows), do: rows |> Enum.reverse() |> List.to_tuple()

  defp part(w, [v | sample], rows) do
    own = elem(w, v)
    part(w, sample, [List.to_tuple(for(u <- sample, do: elem(own, u - v - 1))) | rows])
  end

  defp covered(_left, _known, _w, n, n, _floor), do: []

  defp covered([{v, y} | left], known, w, v, n, floor),
    do: [y | covered(left, known, w, v + 1, n, floor)]

  defp covered(left, known, w, v, n, floor),
    do: [least_cover(known, w, v, elem(w, v), floor) | covered(left, known, w, v + 1, n, floor)]

  defp least_cover([], _w, _v, _own, acc), do: acc

  defp least_cover([{u, y} | known], w, v, own, acc) do
    case if(u < v, do: elem(elem(w, u), v - u - 1), else: elem(own, u - v - 1)) do
      nil -> least_cover(known, w, v, own, acc)
      w2 when w2 - y > acc -> least_cover(known, w, v, own, w2 - y)
      _ -> least_cover(known, w, v, own, acc)
    end
  end

  # `v`'s `k` edges of least reduced cost at the duals `y`. Among equals the one
  # nearest to half the graph away first: where many weigh the same, everybody's
  # first choices would otherwise be the same few vertices.
  #
  # Most of a long row is far from its cheapest edges: an edge out of a sample of the
  # row says which are worth sorting.
  defp cheapest(w, n, v, y, k) do
    step = div(n, 32) + 1
    sample = w |> below(n, v, y, step, nil, 0) |> Enum.sort()

    near =
      case Enum.at(sample, div(k, step) + 2) do
        nil -> below(w, n, v, y, 1, nil, 0)
        {cost, off, _, _} -> below(w, n, v, y, 1, cost, off)
      end

    near = if length(near) < k, do: below(w, n, v, y, 1, nil, 0), else: near
    near |> Enum.sort() |> first(k)
  end

  defp first([{_cost, _off, j, w2} | rest], k) when k > 0, do: [{j, w2} | first(rest, k - 1)]
  defp first(_, _k), do: []

  # Every `step`th vertex's edge to `v`, where the reduced cost is at most `most`
  # (`nil` is more than any number) and, if equal, the distance at most `off`.
  defp below(w, n, v, y, step, most, off) do
    half = div(n, 2)
    acc = later(rem(v, step) + v + 1, n, v, elem(w, v), y, step, half, most, off, [])
    earlier(v - 1 - rem(v, step), v, w, y, step, half, most, off, acc)
  end

  defp later(j, n, _v, _own, _y, _step, _half, _most, _off, acc) when j >= n, do: acc

  defp later(j, n, v, own, y, step, half, most, off, acc) do
    acc = kept(elem(own, j - v - 1), j, j - v, y, half, most, off, acc)
    later(j + step, n, v, own, y, step, half, most, off, acc)
  end

  defp earlier(j, _v, _w, _y, _step, _half, _most, _off, acc) when j < 0, do: acc

  defp earlier(j, v, w, y, step, half, most, off, acc) do
    acc = kept(elem(elem(w, j), v - j - 1), j, v - j, y, half, most, off, acc)
    earlier(j - step, v, w, y, step, half, most, off, acc)
  end

  defp kept(nil, _j, _apart, _y, _half, _most, _off, acc), do: acc

  defp kept(w2, j, apart, y, half, most, off, acc) do
    case elem(y, j) - w2 do
      cost when cost < most ->
        [{cost, abs(apart - half), j, w2} | acc]

      cost when cost == most and abs(apart - half) <= off ->
        [{cost, abs(apart - half), j, w2} | acc]

      _ ->
        acc
    end
  end

  # From every vertex's chosen edges, the graph they make: a tuple with every
  # vertex's edges to either side.
  defp near_lists(chosen) do
    chosen = Enum.with_index(chosen)

    back =
      Enum.reduce(chosen, %{}, fn {row, i}, back ->
        Enum.reduce(row, back, fn {j, w2}, back ->
          case back do
            %{^j => list} -> %{back | j => [{i, w2} | list]}
            _ -> Map.put(back, j, [{i, w2}])
          end
        end)
      end)

    List.to_tuple(for {row, i} <- chosen, do: :lists.usort(row ++ Map.get(back, i, [])))
  end

  # Raised at one end of every edge they do not cover.
  defp cover(lists, dual) do
    Enum.reduce(0..(tuple_size(lists) - 1)//1, dual, fn i, dual ->
      yi = :erlang.map_get(i, dual)
      need = needed(elem(lists, i), i, dual, yi)
      if need > yi, do: %{dual | i => need}, else: dual
    end)
  end

  defp needed([], _i, _dual, need), do: need

  defp needed([{j, w2} | row], i, dual, need) do
    short = w2 - :erlang.map_get(j, dual)
    needed(row, i, dual, if(short > need, do: short, else: need))
  end

  # Every exposed vertex in turn takes the neighbour that is worth most to it at
  # these duals, and raises that one's by what it is worth more than the next: the
  # pair is tight, every other edge stays covered, and whoever it was paired with
  # looks for another.
  defp bid(n, lists, mate, dual, floor) do
    half = div(n, 2)
    queue = for v <- 0..(half - 1)//1, not is_map_key(mate, v), do: v
    bid(queue, half, lists, mate, dual, floor, @bids * n)
  end

  defp bid([], _half, _lists, mate, dual, _floor, _left), do: {mate, dual}
  defp bid(_queue, _half, _lists, mate, dual, _floor, 0), do: {mate, dual}

  defp bid([v | queue], half, lists, mate, dual, floor, left) do
    if is_map_key(mate, v) do
      bid(queue, half, lists, mate, dual, floor, left)
    else
      case best_two(elem(lists, v), dual, mate, nil, nil, nil, nil) do
        {nil, _, _, _} ->
          bid(queue, half, lists, mate, dual, floor, left - 1)

        {most, _u, _next, free} when free != nil and most > floor ->
          mate = mate |> Map.put(v, free) |> Map.put(free, v)
          bid(queue, half, lists, mate, %{dual | v => most}, floor, left - 1)

        {most, u, next, _} when next != nil and next < most and next > floor ->
          old = :erlang.map_get(u, mate)
          mate = mate |> Map.delete(old) |> Map.put(v, u) |> Map.put(u, v)
          dual = %{dual | v => next, u => :erlang.map_get(u, dual) + most - next}
          queue = if old < half, do: [old | queue], else: queue
          bid(queue, half, lists, mate, dual, floor, left - 1)

        {most, _, _, _} ->
          bid(queue, half, lists, mate, %{dual | v => max(most, floor)}, floor, left - 1)
      end
    end
  end

  # What the best neighbour is worth and who it is, what the next is worth, and one
  # of the best that is exposed.
  defp best_two([], _dual, _mate, most, u, next, free), do: {most, u, next, free}

  defp best_two([{x, w2} | row], dual, mate, most, u, next, free) do
    worth = w2 - :erlang.map_get(x, dual)

    cond do
      most == nil or worth > most ->
        best_two(row, dual, mate, worth, x, most, if(is_map_key(mate, x), do: nil, else: x))

      worth == most ->
        free = if free == nil and not is_map_key(mate, x), do: x, else: free
        best_two(row, dual, mate, most, u, worth, free)

      next == nil or worth > next ->
        best_two(row, dual, mate, most, u, worth, free)

      true ->
        best_two(row, dual, mate, most, u, next, free)
    end
  end

  # `lists` with edges added until a perfect matching uses no others, if there is
  # one. Without that the matcher would drive the duals of a whole part of the graph
  # to the floor before the first look at the other edges, and have to begin again.
  #
  # The vertices a search from an exposed one reaches at even distance, `outer`, have
  # no edge out but to those at odd distance, so an edge from one of them to another
  # part, or between two of them, is missing: each gets its cheapest such.
  defp completed(n, w, lists, y, mate, dual) do
    adj = List.to_tuple(for row <- Tuple.to_list(lists), do: heads(row))

    case complete(exposed(n, mate), mate, n, w, adj, y, []) do
      [] ->
        {lists, mate, dual}

      new ->
        lists = with_edges(lists, new)
        {mate, dual} = covering(new, mate, dual)
        {lists, mate, dual}
    end
  end

  defp heads([]), do: []
  defp heads([{j, _} | row]), do: [j | heads(row)]

  defp exposed(n, mate), do: for(v <- 0..(n - 1)//1, not is_map_key(mate, v), do: v)

  defp greedy(exposed, adj, mate) do
    Enum.reduce(exposed, mate, fn v, mate ->
      with false <- is_map_key(mate, v),
           u when u != nil <- Enum.find(elem(adj, v), &(not is_map_key(mate, &1))) do
        mate |> Map.put(v, u) |> Map.put(u, v)
      else
        _ -> mate
      end
    end)
  end

  defp complete(exposed, mate, n, w, adj, y, added) do
    mate = greedy(exposed, adj, mate)

    case CardinalityMatching.cover_more(adj, mate, exposed) do
      {_mate, []} ->
        added

      {mate, stuck} ->
        new =
          Enum.uniq(
            for {outer, links} <- stuck,
                # Reached by an odd step alone.
                odd =
                  List.to_tuple(
                    for v <- 0..(n - 1)//1,
                        do: is_map_key(links, v) and not MapSet.member?(outer, v)
                  ),
                v <- outer,
                {j, w2} <- way_out(w, n, v, y, odd, elem(adj, v)) do
              if v < j, do: {v, j, w2}, else: {j, v, w2}
            end
          )

        if new == [] do
          added
        else
          adj =
            Enum.reduce(new, adj, fn {i, j, _}, adj ->
              adj = put_elem(adj, i, [j | elem(adj, i)])
              put_elem(adj, j, [i | elem(adj, j)])
            end)

          complete(exposed(n, mate), mate, n, w, adj, y, new ++ added)
        end
    end
  end

  # `v`'s cheapest edge that the graph so far does not have and that leads somewhere
  # the search did not get by an odd step alone.
  defp way_out(w, n, v, y, odd, near) do
    own = elem(w, v)

    case way_out(n - 1, v, own, w, y, odd, near, nil, nil, nil) do
      {nil, _, _} -> []
      {_cost, j, w2} -> [{j, w2}]
    end
  end

  defp way_out(-1, _v, _own, _w, _y, _odd, _near, cost, at, weight), do: {cost, at, weight}

  defp way_out(v, v, own, w, y, odd, near, cost, at, weight),
    do: way_out(v - 1, v, own, w, y, odd, near, cost, at, weight)

  defp way_out(j, v, own, w, y, odd, near, cost, at, weight) do
    w2 = if j > v, do: elem(own, j - v - 1), else: elem(elem(w, j), v - j - 1)

    if w2 != nil and elem(y, j) - w2 <= cost and not elem(odd, j) and not :lists.member(j, near),
      do: way_out(j - 1, v, own, w, y, odd, near, elem(y, j) - w2, j, w2),
      else: way_out(j - 1, v, own, w, y, odd, near, cost, at, weight)
  end

  defp with_edges(lists, new) do
    Enum.reduce(new, lists, fn {i, j, w2}, lists ->
      lists = put_elem(lists, i, [{j, w2} | elem(lists, i)])
      put_elem(lists, j, [{i, w2} | elem(lists, j)])
    end)
  end

  # The duals raised at one end of every new edge that they do not cover, and the
  # pairs that are still tight then.
  defp covering(new, mate, dual) do
    Enum.reduce(new, {mate, dual}, fn {i, j, w2}, {mate, dual} ->
      yi = :erlang.map_get(i, dual)
      short = w2 - yi - :erlang.map_get(j, dual)

      if short > 0 do
        mate =
          case mate do
            %{^i => u} -> mate |> Map.delete(i) |> Map.delete(u)
            _ -> mate
          end

        {mate, %{dual | i => yi + short}}
      else
        {mate, dual}
      end
    end)
  end

  # The matcher on the edges in `lists`, from a matching and duals tight on it.
  defp go_on(n, lists, mate, dual, {ceiling, raise_by}) do
    dual = Map.new(dual, fn {v, y} -> {v, y + raise_by} end)
    n |> WeightedMatching.installed(raised(lists, 2 * raise_by), ceiling, mate, dual) |> run()
  end

  defp run(state), do: state |> WeightedMatching.solve() |> elem(0)

  defp raised(lists, more) do
    lists
    |> Tuple.to_list()
    |> Enum.with_index()
    |> Map.new(fn {row, v} -> {v, Map.new(row, fn {u, w2} -> {u, w2 + more} end)} end)
  end

  # The matcher's duals with the blossoms' put into them, on this module's scale.
  defp flat_duals(state, raise_by),
    do: Map.new(WeightedMatching.vertex_duals(state), fn {v, y} -> {v, y - raise_by} end)

  # One pass over all edges against the duals. Without a breach the state is optimal
  # for the whole graph; otherwise the worst are added and the matcher goes on.
  defp price(n, w, lists, state, {_, raise_by} = scale) do
    y = List.to_tuple(for v <- 0..(n - 1)//1, do: Map.fetch!(state.dual, v) - raise_by)
    anc = blossoms(state)

    case breaches(n - 2, n, w, y, anc, []) do
      [] ->
        {state, y, anc}

      breaches ->
        new = worst(breaches, div(n, 2))
        lists = with_edges(lists, new)
        # Flat duals (`vertex_duals/1`): feasible without the blossoms.
        flat = flat_duals(state, raise_by)

        mate =
          Map.filter(state.mate, fn {u, v} ->
            w2 = :erlang.map_get(v, :erlang.map_get(u, state.weight)) - 2 * raise_by
            :erlang.map_get(u, flat) + :erlang.map_get(v, flat) == w2
          end)

        {mate, dual} = covering(new, mate, flat)
        {mate, dual} = bid(n, lists, mate, dual, -raise_by)
        price(n, w, lists, go_on(n, lists, mate, dual, scale), scale)
    end
  end

  defp blossoms(%{parent_of: parents}) when map_size(parents) == 0, do: %{}
  defp blossoms(state), do: WeightedMatching.enclosing_duals(state).anc

  # The edges the duals do not cover, as `[{slack, i, j, weight}]`.
  defp breaches(i, _n, _w, _y, _anc, acc) when i < 0, do: acc

  defp breaches(i, n, w, y, anc, acc),
    do: breaches(i - 1, n, w, y, anc, breaches(n - 1, i, elem(w, i), elem(y, i), y, anc, acc))

  defp breaches(i, i, _own, _yi, _y, _anc, acc), do: acc

  defp breaches(j, i, own, yi, y, anc, acc) do
    w2 = elem(own, j - i - 1)

    # `nil`, no edge, is more than any number.
    if yi + elem(y, j) >= w2 or w2 == nil do
      breaches(j - 1, i, own, yi, y, anc, acc)
    else
      # A blossom around both ends adds its dual.
      case yi + elem(y, j) - w2 + WeightedMatching.shared_dual(anc, i, j) do
        short when short < 0 -> breaches(j - 1, i, own, yi, y, anc, [{short, i, j, w2} | acc])
        _ -> breaches(j - 1, i, own, yi, y, anc, acc)
      end
    end
  end

  # Every vertex's tight edges, neighbours ascending.
  defp tight_rows(n, w, y, anc) do
    List.to_tuple(
      for v <- 0..(n - 1)//1 do
        own = elem(w, v)
        yv = elem(y, v)
        tight_before(v - 1, v, w, yv, y, anc, tight_after(n - 1, v, own, yv, y, anc, []))
      end
    )
  end

  defp tight_after(v, v, _own, _yv, _y, _anc, acc), do: acc

  defp tight_after(j, v, own, yv, y, anc, acc) do
    w2 = elem(own, j - v - 1)
    acc = if tight?(w2, yv + elem(y, j), anc, v, j), do: [{j, div(w2, 2)} | acc], else: acc
    tight_after(j - 1, v, own, yv, y, anc, acc)
  end

  defp tight_before(-1, _v, _w, _yv, _y, _anc, acc), do: acc

  defp tight_before(j, v, w, yv, y, anc, acc) do
    w2 = elem(elem(w, j), v - j - 1)
    acc = if tight?(w2, yv + elem(y, j), anc, j, v), do: [{j, div(w2, 2)} | acc], else: acc
    tight_before(j - 1, v, w, yv, y, anc, acc)
  end

  defp tight?(w2, sum, _anc, _i, _j) when w2 == sum, do: true
  defp tight?(nil, _sum, _anc, _i, _j), do: false
  defp tight?(w2, sum, _anc, _i, _j) when w2 < sum, do: false
  defp tight?(w2, sum, anc, i, j), do: sum + WeightedMatching.shared_dual(anc, i, j) == w2

  # The worst breaches at each vertex, as `[{i, j, weight}]`; among equals as in
  # `cheapest/5`.
  defp worst(breaches, half) do
    breaches
    |> Enum.map(fn {s, i, j, w2} -> {s, abs(j - i - half), i, j, w2} end)
    |> Enum.sort()
    |> Enum.reduce({[], %{}}, fn {_s, _off, i, j, w2}, {new, taken} ->
      a = Map.get(taken, i, 0)
      b = Map.get(taken, j, 0)

      if a < @add or b < @add,
        do: {[{i, j, w2} | new], taken |> Map.put(i, a + 1) |> Map.put(j, b + 1)},
        else: {new, taken}
    end)
    |> elem(0)
  end

  # The weights as a table, doubled as the matcher keeps them: for every vertex a
  # tuple over the later ones, `nil` where there is no edge. A list of a graph with
  # half a million edges takes ten times the room, and as much again for the edges
  # seen from the other end.
  defp table(n, rows), do: List.to_tuple(table(rows, 0, n))

  defp table(_rows, n, n), do: []
  defp table([], i, n), do: table([[]], i, n)

  defp table([row | rows], i, n),
    do: [List.to_tuple(entries(row, i + 1, n)) | table(rows, i + 1, n)]

  defp entries(_row, n, n), do: []
  defp entries([{j, w} | row], j, n), do: [2 * w | entries(row, j + 1, n)]
  defp entries(row, j, n), do: [nil | entries(row, j + 1, n)]

  # `v`'s edges to either side.
  defp edges(w, n, v) do
    before = for j <- 0..(v - 1)//1, w2 = elem(elem(w, j), v - j - 1), do: {j, w2}
    before ++ for j <- (v + 1)..(n - 1)//1, w2 = elem(elem(w, v), j - v - 1), do: {j, w2}
  end

  # ------------------------------------------------------ choosing among them

  @doc """
  All the maximum-weight perfect matchings of the graph (arguments as
  `solve/2`), to choose from step by step with `settle/2`, `across/2` and
  `prefer/2`. `:none` when there is no perfect matching.

  A choice is `%{mate:, near:}`: `mate` is one of the matchings left, `near` the
  tight edges of the vertices whose partner is not known yet, as
  `%{vertex => [{neighbour, weight}]}`, neighbours ascending. Every other vertex has
  the partner `mate` gives it in all the matchings left, and still stands in the
  lists of the others: only a neighbour that is itself in `near` counts.
  """
  def open(n, rows) do
    with {:ok, %{mate: mate, tight: tight}} <- solve(n, rows) do
      near = tight |> Tuple.to_list() |> Enum.with_index() |> Map.new(fn {row, v} -> {v, row} end)
      {:ok, strip(%{near: near, mate: mate})}
    end
  end

  @doc "Whether some tight edge of the choice pairs the undecided `v` with `u`."
  def open?(%{near: near}, v, u) do
    case near do
      %{^v => row, ^u => _} -> List.keymember?(row, u, 0)
      _ -> false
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

  Others that have one partner left after this stay in `near` until `strip/1`.
  """
  def settle(%{near: near, mate: mate} = choice, v) do
    case near do
      %{^v => row} ->
        own = Map.fetch!(mate, v)

        case lower(row, own, near) do
          [] -> fix(choice, v, own, mate)
          lower -> first_partner(lower, choice, v, own)
        end

      _ ->
        choice
    end
  end

  defp lower([{u, _} | row], own, near) when u < own,
    do: if(is_map_key(near, u), do: [u | lower(row, own, near)], else: lower(row, own, near))

  defp lower(_row, _own, _near), do: []

  defp first_partner(lower, %{near: near, mate: mate} = choice, v, own) do
    held = Map.drop(mate, [v, own])
    adj = fn x -> undecided(Map.fetch!(near, x), near) end

    # The lowest of all is mostly free, and who else is does not matter then.
    {free, links} =
      CardinalityMatching.exposed_instead(adj, held, own, MapSet.new([v]), hd(lower))

    case Enum.drop_while(lower, &(not MapSet.member?(free, &1))) do
      [] ->
        fix(choice, v, own, mate)

      [u | _] = candidates ->
        paired = held |> CardinalityMatching.expose(u, links) |> Map.put(v, u) |> Map.put(u, v)

        if as_heavy?(near, paired, mate),
          do: fix(choice, v, u, paired),
          else: solve_for(choice, v, candidates ++ [own])
    end
  end

  # The neighbours in a row that are undecided themselves.
  defp undecided([], _near), do: []

  defp undecided([{u, _} | row], near),
    do: if(is_map_key(near, u), do: [u | undecided(row, near)], else: undecided(row, near))

  # `settle/2` by solving, `candidates` in the order wanted and the last of them the
  # partner `v` has: somebody lower or, if none will do, no change. That some of them
  # may be in no perfect matching at all changes nothing. What `v`'s edges
  # get on top decides nothing once `v` has left, so the edges kept keep the
  # weights they had.
  defp solve_for(%{near: near, mate: mate}, v, candidates) do
    extra = candidates |> Enum.reverse() |> Enum.with_index(1) |> Map.new()
    span = map_size(extra) + 1

    {:ok, paired, tight} =
      solve_part(near, fn
        ^v, u, w -> w * span + Map.get(extra, u, 0)
        u, ^v, w -> w * span + Map.get(extra, u, 0)
        _, _, w -> w * span
      end)

    kept =
      Map.new(tight, fn {x, row} ->
        own = Map.fetch!(near, x)
        {x, for({u, _} <- row, do: List.keyfind!(own, u, 0))}
      end)

    fix(%{near: kept}, v, Map.fetch!(paired, v), Map.merge(mate, paired))
  end

  defp fix(%{near: near}, v, u, mate),
    do: %{near: near |> Map.delete(v) |> Map.delete(u), mate: mate}

  @doc """
  Of the matchings left, those whose undecided pairs all have one end in `side`, a
  tuple with `true` or `false` for every vertex; `:no` when that cannot be shown to
  leave any.
  """
  def across(choice, side) do
    %{near: near, mate: mate} = strip(choice)

    kept_near =
      Map.new(near, fn {v, row} -> {v, crossing(row, elem(side, v), side, near)} end)

    kept =
      for {v, _} <- near,
          u = Map.fetch!(mate, v),
          elem(side, v) != elem(side, u),
          into: %{},
          do: {v, u}

    adj = fn v -> kept_near |> Map.fetch!(v) |> Enum.map(&elem(&1, 0)) end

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

    if paired != :no and as_heavy?(near, paired, mate),
      do: {:ok, strip(%{near: kept_near, mate: Map.merge(mate, paired)})},
      else: :no
  end

  defp crossing([], _own, _side, _near), do: []

  defp crossing([{u, _} = edge | row], own, side, near) do
    if elem(side, u) != own and is_map_key(near, u),
      do: [edge | crossing(row, own, side, near)],
      else: crossing(row, own, side, near)
  end

  @doc """
  Of the matchings left, those with the largest sum of `value` over their
  undecided pairs: a non-negative integer, asked with the lower number first.
  """
  def prefer(choice, value) do
    %{near: near, mate: mate} = choice = strip(choice)

    if near == %{} do
      choice
    else
      near =
        Map.new(near, fn {v, row} ->
          {v,
           for(
             {u, w} <- row,
             is_map_key(near, u),
             do: {u, if(v < u, do: {w, value.(v, u)}, else: w)}
           )}
        end)

      top =
        Enum.reduce(near, 0, fn {_, row}, acc ->
          Enum.reduce(row, acc, fn
            {_, {_, x}}, acc -> max(acc, x)
            _, acc -> acc
          end)
        end)

      span = top * div(map_size(near), 2) + 1
      {:ok, paired, tight} = solve_part(near, fn _, _, {w, x} -> w * span + x end)
      strip(%{near: tight, mate: Map.merge(mate, paired)})
    end
  end

  # `solve/2` on the undecided part, every edge with the weight `weigh` gives it from
  # its lower end, its higher end and what the row of the lower one holds:
  # `{:ok, mate, near}`.
  defp solve_part(near, weigh) do
    names = near |> Map.keys() |> Enum.sort()
    number = names |> Enum.with_index() |> Map.new()
    name = List.to_tuple(names)

    rows =
      for v <- names do
        for {u, w} <- Map.fetch!(near, v),
            u > v,
            is_map_key(near, u),
            do: {Map.fetch!(number, u), weigh.(v, u, w)}
      end

    least =
      Enum.reduce(rows, nil, fn row, acc -> Enum.reduce(row, acc, &min(elem(&1, 1), &2)) end)

    rows = for row <- rows, do: for({j, w} <- row, do: {j, w - least})

    with {:ok, %{mate: mate, tight: tight}} <- solve(map_size(near), rows) do
      mate = Map.new(mate, fn {i, j} -> {elem(name, i), elem(name, j)} end)

      near =
        Map.new(number, fn {v, i} ->
          {v, for({j, w} <- elem(tight, i), do: {elem(name, j), w + least})}
        end)

      {:ok, mate, near}
    end
  end

  @doc """
  The same choice, the vertices that have only one partner left taken out of `near`.

  A vertex with one tight edge is paired along it in every matching left, and
  without the two others may have one left. What remains is undecided.
  """
  def strip(%{near: near, mate: mate}),
    do: %{
      near: strip_from(near, for({v, row} <- near, single(row, near, nil), do: v)),
      mate: mate
    }

  defp strip_from(near, []), do: near

  defp strip_from(near, [v | queue]) do
    u = is_map_key(near, v) && single(Map.fetch!(near, v), near, nil)

    if u do
      others = near |> Map.fetch!(u) |> undecided(near) |> List.delete(v)
      near = near |> Map.delete(v) |> Map.delete(u)
      strip_from(near, for(x <- others, single(Map.fetch!(near, x), near, nil), do: x) ++ queue)
    else
      strip_from(near, queue)
    end
  end

  # The one undecided neighbour in a row, `nil` if there are more.
  defp single([], _near, one), do: one

  defp single([{u, _} | row], near, one) do
    cond do
      not is_map_key(near, u) -> single(row, near, one)
      one == nil -> single(row, near, u)
      true -> nil
    end
  end

  # Whether the pairs of the vertices in `near` weigh the same in both matchings.
  # Each pair is counted twice.
  defp as_heavy?(near, one, other) do
    Enum.reduce(near, 0, fn {v, row}, acc ->
      case {Map.fetch!(one, v), Map.fetch!(other, v)} do
        {u, u} -> acc
        {a, b} -> acc + weight(row, a) - weight(row, b)
      end
    end) == 0
  end

  defp weight(row, u), do: row |> List.keyfind!(u, 0) |> elem(1)
end
