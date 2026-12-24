defmodule Ainalrami.OptimalMatchingsTest do
  @moduledoc """
  `Ainalrami.OptimalMatchings` against a list of every perfect matching: the
  weight it finds, the edges it calls tight, and the choices among all the best
  matchings, on small random graphs with few different weights, so that ties are
  everywhere.
  """
  use ExUnit.Case, async: true

  alias Ainalrami.OptimalMatchings
  alias Ainalrami.WeightedMatching

  # A graph on `n` vertices: every edge there with `share` in a hundred, its weight
  # one of `kinds` values.
  defp graph(seed, n, share, kinds) do
    draw = fn key, range -> :erlang.phash2({seed, key}, range) end

    for i <- 0..(n - 1) do
      for j <- (i + 1)..(n - 1)//1, draw.({:edge, i, j}, 100) < share do
        {j, draw.({:weight, i, j}, kinds)}
      end
    end
  end

  defp weights(rows) do
    for {row, i} <- Enum.with_index(rows), {j, w} <- row, into: %{}, do: {{i, j}, w}
  end

  # Every perfect matching, as `%{vertex => partner}`.
  defp all(n, weights), do: list(Enum.to_list(0..(n - 1)), weights)

  defp list([], _weights), do: [%{}]

  defp list([i | rest], weights) do
    for j <- rest, is_map_key(weights, {i, j}), others <- list(List.delete(rest, j), weights) do
      others |> Map.put(i, j) |> Map.put(j, i)
    end
  end

  defp total(matching, weights),
    do: Enum.sum(for {i, j} <- matching, i < j, do: Map.fetch!(weights, {i, j}))

  defp best(matchings, weights) do
    top = matchings |> Enum.map(&total(&1, weights)) |> Enum.max(fn -> nil end)
    Enum.filter(matchings, &(total(&1, weights) == top))
  end

  # The matchings a choice still holds, by brute force over its undecided part. A row
  # may still name a vertex that is decided.
  defp left(%{near: near, mate: mate}) do
    weights =
      for {i, row} <- near, {j, w} <- row, i < j, is_map_key(near, j), into: %{}, do: {{i, j}, w}

    near
    |> Map.keys()
    |> Enum.sort()
    |> list(weights)
    |> best(weights)
    |> MapSet.new(&Map.merge(mate, &1))
  end

  defp cases do
    for seed <- 1..1200 do
      n = 2 * (1 + rem(seed, 5))

      {seed, n,
       graph(seed, n, Enum.at([100, 80, 55], rem(seed, 3)), Enum.at([1, 2, 3, 6], rem(seed, 4)))}
    end
  end

  test "one best matching, and all of them within the tight edges" do
    found =
      for {seed, n, rows} <- cases() do
        weights = weights(rows)
        best = best(all(n, weights), weights)

        case OptimalMatchings.solve(n, rows) do
          :none ->
            assert best == [], "seed #{seed}"
            :none

          {:ok, %{mate: mate, tight: tight}} ->
            assert mate in best, "seed #{seed}"

            for matching <- best, {i, j} <- matching do
              assert {j, Map.fetch!(weights, {min(i, j), max(i, j)})} in elem(tight, i),
                     "seed #{seed}: {#{i}, #{j}}"
            end

            :ok
        end
      end

    assert Enum.count(found, &(&1 == :none)) > 50 and Enum.count(found, &(&1 == :ok)) > 500
  end

  # A swap can weigh less than the rest only with a blossom in the dual solution, and
  # `settle/2` then solves again. Few graphs this small get there and still have the
  # partner at stake: these are the ones among 40,000 where leaving out the partner
  # the vertex already had gives a wrong answer.
  @solved_again [8303, 10_447, 11_571, 12_624, 13_825, 13_942, 14_051, 14_290, 14_554, 15_454] ++
                  [17_525, 27_075, 30_532, 31_022, 31_209, 31_754, 32_564, 35_024, 36_411, 38_329]

  test "settling every vertex in turn finds the first best matching" do
    larger =
      for seed <- Enum.concat(1..1000, @solved_again), do: {seed, 10, graph(seed, 10, 70, 3)}

    for {seed, n, rows} <- cases() ++ larger,
        weights = weights(rows),
        [_ | _] = best <- [best(all(n, weights), weights)] do
      {:ok, choice} = OptimalMatchings.open(n, rows)
      assert left(choice) == MapSet.new(best), "seed #{seed}"

      order = Enum.sort_by(0..(n - 1), &:erlang.phash2({seed, :order, &1}))

      {_, choice} =
        Enum.reduce(order, {best, choice}, fn v, {best, choice} ->
          lowest = best |> Enum.map(&Map.fetch!(&1, v)) |> Enum.min()
          best = Enum.filter(best, &(Map.fetch!(&1, v) == lowest))
          choice = OptimalMatchings.settle(choice, v)
          assert left(choice) == MapSet.new(best), "seed #{seed}, vertex #{v}"
          {best, choice}
        end)

      assert OptimalMatchings.strip(choice).near == %{}
    end
  end

  test "keeping only the pairs across, and preferring a value per pair" do
    answers =
      for {seed, n, rows} <- cases(),
          weights = weights(rows),
          [_, _ | _] = best <- [best(all(n, weights), weights)] do
        {:ok, choice} = OptimalMatchings.open(n, rows)
        value = fn i, j -> :erlang.phash2({seed, :value, i, j}, 4) end

        # The pairs all best matchings share are decided, and asked nothing.
        sum = fn matching ->
          Enum.sum(for {i, j} <- matching, i < j, is_map_key(choice.near, i), do: value.(i, j))
        end

        top = best |> Enum.map(sum) |> Enum.max()

        assert left(OptimalMatchings.prefer(choice, value)) ==
                 best |> Enum.filter(&(sum.(&1) == top)) |> MapSet.new(),
               "seed #{seed}"

        side = List.to_tuple(for i <- 0..(n - 1), do: :erlang.phash2({seed, :side, i}, 2) == 0)

        kept =
          Enum.filter(best, fn matching ->
            Enum.all?(matching, fn {i, j} ->
              not is_map_key(choice.near, i) or elem(side, i) != elem(side, j)
            end)
          end)

        case OptimalMatchings.across(choice, side) do
          {:ok, choice} ->
            assert left(choice) == MapSet.new(kept), "seed #{seed}"
            :some

          # It may miss some, but only where the dual solution has blossoms.
          :no ->
            if kept == [], do: :none, else: :missed
        end
      end

    counts = Enum.frequencies(answers)
    assert counts[:some] > 50 and counts[:none] > 50
    assert Map.get(counts, :missed, 0) < 10
  end

  # The solver starts from prices worked out on part of the graph; too low a price for a
  # vertex outside that part stops the matcher halfway. Graphs with few edges and with
  # weights that hardly differ are where that happened.
  test "starting from part of the graph, whatever the weights look like" do
    outcomes =
      for seed <- 1..240 do
        draw = fn key, range -> :erlang.phash2({seed, key}, range) end
        n = 2 * (21 + draw.(:n, 40))
        kinds = Enum.at([1, 3, 40, 1_000_000], draw.(:kinds, 4))
        rows = graph(seed, n, Enum.at([100, 60, 25, 8, 4], rem(seed, 5)), kinds)
        weights = weights(rows)

        # A perfect matching first, then the weight.
        raised = for {{i, j}, w} <- weights, do: {i, j, w + kinds * n}
        reference = WeightedMatching.solve(n, raised)

        case OptimalMatchings.open(n, rows) do
          :none ->
            assert map_size(reference) < n, "seed #{seed}"
            :none

          {:ok, %{mate: mate}} ->
            assert map_size(mate) == n
            assert total(mate, weights) == total(reference, weights), "seed #{seed}"
            :some
        end
      end

    counts = Enum.frequencies(outcomes)
    assert counts[:some] > 100 and counts[:none] > 10
  end

  test "a graph too large for all its edges at once: as heavy as the matcher's own" do
    # Random weights, and weights like the opposition's, a product of either end's
    # numbers: there the edges tried first leave out many that matter.
    product = fn seed, n ->
      [a, b] =
        for key <- [:a, :b] do
          List.to_tuple(for i <- 0..(n - 1), do: :erlang.phash2({seed, key, i}, 200))
        end

      for i <- 0..(n - 1) do
        for j <- (i + 1)..(n - 1)//1, :erlang.phash2({seed, i, j}, 8) > 0 do
          {j, 100_000 - elem(a, i) * elem(b, j) - elem(b, i) * elem(a, j)}
        end
      end
    end

    for seed <- 1..12, n <- [60, 90, 130] do
      rows =
        if rem(seed, 4) == 0 do
          product.(seed, n)
        else
          share = if rem(seed, 2) == 0, do: 100, else: 40
          graph(seed, n, share, Enum.at([3, 500, 100_000], rem(seed, 3)))
        end

      weights = weights(rows)
      raised = for {{i, j}, w} <- weights, do: {i, j, w + 100_000 * n}
      reference = WeightedMatching.solve(n, raised)

      # Also from one edge per vertex, which leaves nearly all the work to the pass
      # over the edges not tried.
      for start <- [1, 24] do
        {:ok, %{mate: mate, tight: tight}} = OptimalMatchings.solve(n, rows, start)
        assert map_size(mate) == n
        assert total(mate, weights) == total(reference, weights), "seed #{seed}, start #{start}"

        for {i, j} <- reference do
          assert List.keymember?(elem(tight, i), j, 0), "seed #{seed}, start #{start}"
        end
      end
    end
  end
end
