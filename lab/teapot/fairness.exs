# The Teapot system against FIDE Dutch on the same simulated tournaments.
#
#     cd lab
#     mix run teapot/fairness.exs <players> <rounds> <tournaments> <rating spread> <rating error>
#     mix run teapot/fairness.exs 60 9 250 200 100
#
# A star marks a difference with Dutch larger than chance (1.96 standard errors).
# The last lines are the share of pairs of players in the right order, less Dutch's.

Code.require_file("tournaments.exs", __DIR__)
alias Teapot.{Field, Luck, Play}

[n, rounds, count, spread, miss] = Enum.map(System.argv(), &String.to_integer/1)

systems = [
  {"FIDE Dutch", []},
  {"four rules", [float_memory: :after_c21, colour_memory: :both, bad_luck: true, colour_tie: :lower_white]},
  {"Teapot", [float_memory: :after_c21, colour_memory: :both, bad_luck: true, colour_tie: :lower_white, opposition: true]}
]

measure = fn field, history, record, seed ->
  state = Field.state(n, history)
  players = Map.values(state)
  times = fn p, way -> Enum.count(p.floats, &(&1 == way)) end
  most = fn p -> max(times.(p, :down), times.(p, :up)) end
  share = fn test -> 100 * Enum.count(players, test) / n end

  boards = for {before, pairs, _} <- record, {w, b} <- pairs, do: {before[w], before[b]}
  per_100 = fn number -> 100 * number / length(boards) end

  refused =
    for {w, b} <- boards, {p, colour} <- [{w, :w}, {b, :b}], Field.due(p) not in [nil, colour] do
      p.rank
    end

  refusals = Enum.frequencies(refused)
  refused_share = fn k -> 100 * Enum.count(refusals, fn {_, times} -> times >= k end) / n end

  {trf_players, _} = Play.position(field, history)
  bars = trf_players |> Ainalrami.Pairing.bad_luck() |> Map.values() |> Enum.map(& &1.total)
  bar_share = fn test -> 100 * Enum.count(bars, test) / n end

  # What the top half of the seeding gets a player, less what the other half gets.
  lead = fn value ->
    {top, low} = Enum.split_with(players, &(&1.rank <= div(n, 2)))
    average = fn list -> Enum.sum(Enum.map(list, value)) / length(list) end
    average.(top) - average.(low)
  end

  # How strong everybody's opponents really were, against the others who finished on
  # the same score.
  faced =
    Map.new(players, fn p ->
      {p.rank, Enum.sum(Enum.map(p.opponents, &field.strength[&1])) / max(length(p.opponents), 1)}
    end)

  harder =
    for {_score, [_, _ | _] = same} <- Enum.group_by(players, & &1.score),
        average = Enum.sum(Enum.map(same, &faced[&1.rank])) / length(same),
        p <- same,
        do: faced[p.rank] - average

  repeats =
    Enum.map(players, fn p ->
      p.colours |> Enum.chunk_every(2, 1, :discard) |> Enum.count(fn [a, b] -> a == b end)
    end)

  # The final table: points, Buchholz cut 1, Buchholz, then a coin. Not the
  # rating, which would help the strong.
  table =
    Map.new(players, fn p ->
      scores = p.opponents |> Enum.map(&state[&1].score) |> Enum.sort()
      coin = Luck.uniform({seed, :coin, p.rank})
      {p.rank, {p.score, scores |> Enum.drop(1) |> Enum.sum(), Enum.sum(scores), coin}}
    end)

  right =
    for i <- 1..(n - 1), j <- (i + 1)..n do
      field.strength[i] > field.strength[j] == table[i] > table[j]
    end

  %{
    twice: share.(&(most.(&1) >= 2)),
    three: share.(&(most.(&1) >= 3)),
    never: share.(&(most.(&1) == 0)),
    score_gaps: per_100.(Enum.count(boards, fn {w, b} -> w.score != b.score end)),
    big_gaps: per_100.(Enum.count(boards, fn {w, b} -> abs(w.score - b.score) > 1 end)),
    refused: per_100.(length(refused)),
    refused_2: refused_share.(2),
    refused_3: refused_share.(3),
    bar_0: bar_share.(&(&1 == 0)),
    bar_4: bar_share.(&(&1 >= 4)),
    bar_5: bar_share.(&(&1 >= 5)),
    repeats: Enum.sum(repeats) / n,
    white_lead: lead.(& &1.difference),
    refused_lead: lead.(&Map.get(refusals, &1.rank, 0)),
    opposition: :math.sqrt(Enum.sum(Enum.map(harder, &(&1 * &1))) / length(harder)),
    hard: 100 * Enum.count(harder, &(&1 > 50)) / n,
    uneven: share.(&(abs(&1.difference) >= 2)),
    order: 100 * Enum.count(right, & &1) / length(right)
  }
end

rows =
  500_001..(500_000 + count)
  |> Task.async_stream(
    fn seed ->
      field = Play.field(n, rounds, spread, miss, seed)

      Map.new(systems, fn {name, extra} ->
        case Play.tournament(extra, field, seed) do
          {:ok, history, record} -> {name, measure.(field, history, record, seed)}
          {:stuck, _} -> {name, nil}
        end
      end)
    end,
    timeout: :infinity,
    ordered: false
  )
  |> Enum.map(fn {:ok, row} -> row end)
  |> Enum.reject(fn row -> Enum.any?(Map.values(row), &is_nil/1) end)

columns = [
  twice: "floated 2x+",
  three: "3x+",
  never: "never",
  score_gaps: "across",
  big_gaps: ">0.5 apart",
  refused: "refused",
  refused_2: "refused 2x+",
  refused_3: "3x+",
  bar_0: "bar 0",
  bar_4: "bar 4+",
  bar_5: "bar 5+",
  repeats: "col. twice",
  white_lead: "White lead",
  refused_lead: "ref. lead",
  opposition: "opp. spread",
  hard: "50+ harder",
  uneven: "2+ uneven",
  order: "order right"
]

IO.puts("#{n} players, #{rounds} rounds, #{length(rows)} tournaments")

IO.puts(
  String.duplicate(" ", 20) <>
    Enum.map_join(columns, "", fn {_, name} -> String.pad_leading(name, 12) end)
)

for {name, _} <- systems do
  cells =
    Enum.map_join(columns, "", fn {key, _} ->
      values = Enum.map(rows, & &1[name][key])
      differences = Enum.map(rows, &(&1[name][key] - &1["FIDE Dutch"][key]))
      mean = Enum.sum(differences) / length(rows)
      variance = Enum.sum(Enum.map(differences, &((&1 - mean) ** 2))) / length(rows)
      star = if abs(mean) > 1.96 * :math.sqrt(variance / length(rows)), do: "*", else: " "

      String.pad_leading(
        :erlang.float_to_binary(Enum.sum(values) / length(rows), decimals: 2) <> star,
        12
      )
    end)

  IO.puts(String.pad_trailing(name, 20) <> cells)
end

for {name, _} <- tl(systems) do
  differences = Enum.map(rows, &(&1[name].order - &1["FIDE Dutch"].order))
  mean = Enum.sum(differences) / length(rows)
  variance = Enum.sum(Enum.map(differences, &((&1 - mean) ** 2))) / length(rows)
  margin = 1.96 * :math.sqrt(variance / length(rows))
  IO.puts("order, #{name} less Dutch: #{Float.round(mean, 2)} +- #{Float.round(margin, 2)}")
end
