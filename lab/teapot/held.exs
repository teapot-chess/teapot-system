# Mario Held's comparison of two Swiss systems ("Swiss Dubov and FIDE Swiss
# (Dutch)", tec.fide.com), with the Teapot system in Dubov's place.
#
#     cd lab
#     mix run teapot/held.exs <A|B|C> <tournaments> <draw share> <rating error> <first seed> <file>
#     mix run teapot/held.exs A 5000 1.0 0 1 a.bin
#
# A: 68 players, 2150-2615. B: 140 players, 1416-2599. C: 142 players, 2150-2615.
# Nine rounds. As in the paper the ratings are the same in every tournament and are
# the real strength, unless a rating error is given. Of his ratings only the first
# ten of B and C are published; the others are filled in evenly down to the lowest.
# Final order: points, Buchholz cut 1, APRO, then a coin. `held_report.exs` reads the file.

Code.require_file("tournaments.exs", __DIR__)

defmodule Held do
  alias Teapot.{Field, Luck, Play}

  @rounds 9
  @teapot [
    float_memory: :after_c21,
    colour_memory: :both,
    bad_luck: true,
    colour_tie: :lower_white,
    opposition: true
  ]
  def systems, do: [dutch: [], teapot: @teapot]

  def ratings("B"),
    do: fill([2599, 2572, 2510, 2446, 2443, 2405, 2374, 2339, 2303, 2298], 1416, 140)

  def ratings("C"),
    do: fill([2615, 2605, 2600, 2590, 2580, 2572, 2570, 2568, 2559, 2553], 2150, 142)

  # The same shape as C, with fewer players.
  def ratings("A") do
    c = ratings("C")
    for i <- 0..67, do: Enum.at(c, round(i * 141 / 67))
  end

  defp fill(top, low, n) do
    left = n - length(top)
    from = List.last(top)
    top ++ for i <- 1..left, do: round(from - (from - low) * i / left)
  end

  def field(group, miss, seed) do
    seeded = group |> ratings() |> Enum.with_index(1)

    %{
      n: length(seeded),
      rounds: @rounds,
      ratings: Map.new(seeded, fn {r, i} -> {i, r} end),
      strength: Map.new(seeded, fn {r, i} -> {i, r + miss * Luck.normal({seed, :miss, i})} end)
    }
  end

  def expected(white, black), do: 1 / (1 + :math.pow(10, (black - white - 35) / 400))

  # The same luck for the same two players in the same round, whatever the system.
  def result(field, share, seed, t, w, b) do
    expected = expected(field.strength[w], field.strength[b])
    draw = share * min(expected, 1 - expected)
    {low, high} = {min(w, b), max(w, b)}
    luck = Luck.uniform({seed, :game, t, low, high})
    win = if(low == w, do: expected, else: 1 - expected) - draw / 2

    {for_low, for_high} =
      cond do
        luck < win -> {"1", "0"}
        luck < win + draw -> {"=", "="}
        true -> {"0", "1"}
      end

    if low == w, do: {for_low, for_high}, else: {for_high, for_low}
  end

  def play(extra, field, share, seed) do
    Enum.reduce(1..@rounds, {[], []}, fn t, {history, record} ->
      {players, opts} = Play.position(field, history)
      pairs = Ainalrami.Pairing.pair_next_round(players, extra ++ opts)
      state = Field.state(field.n, history)

      games =
        Enum.reduce(pairs, %{}, fn {w, b}, games when b != nil ->
          {for_white, for_black} = result(field, share, seed, t, w, b)
          Map.merge(games, %{w => {b, :w, for_white}, b => {w, :b, for_black}})
        end)

      {history ++ [games], record ++ [{state, pairs}]}
    end)
  end

  def measure(field, {history, record}, seed) do
    n = field.n
    state = Field.state(n, history)
    mean = fn list -> Enum.sum(list) / length(list) end

    aro = Map.new(state, fn {i, p} -> {i, mean.(Enum.map(p.opponents, &field.ratings[&1]))} end)
    real = Map.new(state, fn {i, p} -> {i, mean.(Enum.map(p.opponents, &field.strength[&1]))} end)

    performance =
      Map.new(state, fn {i, p} ->
        {i, round(aro[i]) + Ainalrami.Tiebreaks.Rating.dp(round(100 * p.score / (2 * @rounds)))}
      end)

    order =
      Enum.sort_by(
        1..n,
        fn i ->
          p = state[i]
          scores = p.opponents |> Enum.map(&state[&1].score) |> Enum.sort()
          apro = round(mean.(Enum.map(p.opponents, &performance[&1])))
          {p.score, scores |> tl() |> Enum.sum(), apro, Luck.uniform({seed, :coin, i})}
        end,
        :desc
      )

    place = order |> Enum.with_index(1) |> Map.new()
    strongest = field.strength |> Enum.sort_by(&(-elem(&1, 1))) |> Enum.map(&elem(&1, 0))
    ideal = strongest |> Enum.with_index(1) |> Map.new()

    boards = for {before, pairs} <- record, {w, b} <- pairs, do: {before[w], before[b]}

    refused =
      for {w, b} <- boards,
          {p, colour} <- [{w, :w}, {b, :b}],
          Field.due(p) not in [nil, colour],
          do: p.rank

    refusals = Enum.frequencies(refused)
    players = Map.values(state)
    share = fn test -> 100 * Enum.count(players, test) / n end
    times = fn p, way -> Enum.count(p.floats, &(&1 == way)) end
    {trf_players, _} = Play.position(field, history)
    bar = trf_players |> Ainalrami.Pairing.bad_luck() |> Map.new(fn {i, b} -> {i, b.total} end)

    # Pairs of players in the right order; and by how many places players are off.
    placed = Enum.map(strongest, &place[&1])

    {right, _} =
      Enum.reduce(placed, {0, []}, fn p, {sum, seen} ->
        {sum + Enum.count(seen, &(&1 < p)), [p | seen]}
      end)

    podium = Enum.take(order, 3)

    # How uneven the opponents were of players who finished on the same score.
    uneven =
      for {_, [_, _ | _] = same} <- Enum.group_by(players, & &1.score),
          average = mean.(Enum.map(same, &real[&1.rank])),
          p <- same,
          do: real[p.rank] - average

    %{
      place: for(i <- 1..n, do: place[i]),
      score: for(i <- 1..n, do: state[i].score),
      aro: for(i <- 1..n, do: aro[i]),
      figures: %{
        order: 100 * right / (n * (n - 1) / 2),
        off: mean.(for i <- 1..n, do: abs(place[i] - ideal[i])),
        off_top10: mean.(for i <- Enum.take(strongest, 10), do: abs(place[i] - ideal[i])),
        best_wins: if(hd(order) == hd(strongest), do: 100, else: 0),
        winner_seed: ideal[hd(order)],
        podium_seed: mean.(Enum.map(podium, &ideal[&1])),
        podium_true: Enum.count(podium, &(ideal[&1] <= 3)),
        opp_spread: :math.sqrt(mean.(Enum.map(uneven, &(&1 * &1)))),
        opp_hard: 100 * Enum.count(uneven, &(&1 > 50)) / n,
        floated_2: share.(&(max(times.(&1, :down), times.(&1, :up)) >= 2)),
        refused_2: share.(&(Map.get(refusals, &1.rank, 0) >= 2)),
        refused_3: share.(&(Map.get(refusals, &1.rank, 0) >= 3)),
        bar_4: share.(&(bar[&1.rank] >= 4)),
        bar_0: share.(&(bar[&1.rank] == 0)),
        across: 100 * Enum.count(boards, fn {w, b} -> w.score != b.score end) / length(boards),
        uneven_2: share.(&(abs(&1.difference) >= 2)),
        same_twice:
          mean.(
            for p <- players do
              p.colours |> Enum.chunk_every(2, 1, :discard) |> Enum.count(fn [a, b] -> a == b end)
            end
          )
      }
    }
  end

  # Everybody against everybody twice: what the order looks like with many games.
  def double_round_robin(group, share, seed) do
    :rand.seed(:exsss, {seed, 4711, 1})
    ratings = group |> ratings() |> List.to_tuple()
    n = tuple_size(ratings)

    scores =
      for w <- 1..n, b <- 1..n, w != b, reduce: %{} do
        scores ->
          expected = expected(elem(ratings, w - 1), elem(ratings, b - 1))
          draw = share * min(expected, 1 - expected)
          luck = :rand.uniform()

          {x, y} =
            cond do
              luck < expected - draw / 2 -> {2, 0}
              luck < expected + draw / 2 -> {1, 1}
              true -> {0, 2}
            end

          scores |> Map.update(w, x, &(&1 + x)) |> Map.update(b, y, &(&1 + y))
      end

    order = Enum.sort_by(1..n, &{-scores[&1], :rand.uniform()})
    place = order |> Enum.with_index(1) |> Map.new()
    for i <- 1..n, do: place[i]
  end
end

if System.argv() != [] do
  [group, count, share, miss, first, file] = System.argv()

  {count, miss, first} =
    {String.to_integer(count), String.to_integer(miss), String.to_integer(first)}

  {share, _} = Float.parse(share)

  run = fn seeds, work ->
    seeds
    |> Task.async_stream(work, timeout: :infinity, ordered: true)
    |> Enum.map(fn {:ok, row} -> row end)
  end

  rows =
    run.(first..(first + count - 1), fn i ->
      seed = {:held, group, i}
      field = Held.field(group, miss, seed)

      Map.new(Held.systems(), fn {name, extra} ->
        {name, Held.measure(field, Held.play(extra, field, share, seed), seed)}
      end)
    end)

  drr =
    if miss == 0,
      do: run.(1..min(count, 400), &Held.double_round_robin(group, share, &1)),
      else: []

  File.write!(
    file,
    :erlang.term_to_binary(%{group: group, share: share, miss: miss, rows: rows, drr: drr}, [
      :compressed
    ])
  )

  IO.puts("#{group}: #{count} tournaments, draw share #{share}, rating error #{miss}: #{file}")
end
