# The same position paired twice, by FIDE Dutch and by Teapot: what does that one
# round cost by FIDE's own yardsticks? Half of the positions come from tournaments
# played with Dutch, half from tournaments played with Teapot.
#
#     cd lab
#     mix run teapot/one_round.exs <players> <rounds> <tournaments>

Code.require_file("tournaments.exs", __DIR__)
alias Ainalrami.Pairing
alias Teapot.{Field, Play}

[n, rounds, count] = Enum.map(System.argv(), &String.to_integer/1)

rule = [
  float_memory: :after_c21,
  colour_memory: :both,
  bad_luck: true,
  colour_tie: :lower_white,
  opposition: true
]

# Refusals so far, for everybody, counted along the way.
refusals = fn history ->
  {_, had} =
    Enum.reduce(history, {[], %{}}, fn round, {past, had} ->
      state = Field.state(n, past)

      {past ++ [round],
       for({i, {o, c, _}} <- round, o != nil, Field.due(state[i]) not in [nil, c], reduce: had) do
         had -> Map.update(had, i, 1, &(&1 + 1))
       end}
    end)

  had
end

cost = fn pairs, state, had ->
  games = for {a, b} <- pairs, b != nil, do: {state[a], state[b]}
  refused = for {a, b} <- games, {p, c} <- [{a, :w}, {b, :b}], Field.due(p) not in [nil, c], do: p
  uneven = fn p -> abs(p.difference) >= 1 end

  across =
    for {a, b} <- games, a.score != b.score, do: if(a.score > b.score, do: {a, b}, else: {b, a})

  recent = fn p, way -> way in Enum.take(p.floats, 2) end

  %{
    games_across_scores: length(across),
    score_distance: Enum.sum(for {a, b} <- across, do: a.score - b.score) / 2,
    refused: length(refused),
    refused_strong_claim: Enum.count(refused, uneven),
    float_repeated_within_two_rounds:
      Enum.count(across, fn {a, _} -> recent.(a, :down) end) +
        Enum.count(across, fn {_, b} -> recent.(b, :up) end),
    refused_before: Enum.count(refused, &(Map.get(had, &1.rank, 0) > 0)),
    float_repeated_ever:
      Enum.count(across, fn {a, _} -> :down in a.floats end) +
        Enum.count(across, fn {_, b} -> :up in b.floats end)
  }
end

rows =
  800_001..(800_000 + count)
  |> Task.async_stream(
    fn seed ->
      field = Play.field(n, rounds, 200, 100, seed)

      case Play.tournament(if(rem(seed, 2) == 0, do: rule, else: []), field, seed) do
        {:ok, history, _} ->
          for t <- 1..(rounds - 1) do
            past = Enum.take(history, t)
            {players, opts} = Play.position(field, past)
            state = Field.state(n, past)
            had = refusals.(past)

            {cost.(Pairing.pair_next_round(players, opts), state, had),
             cost.(Pairing.pair_next_round(players, rule ++ opts), state, had)}
          end

        _ ->
          []
      end
    end,
    timeout: :infinity,
    ordered: false
  )
  |> Enum.flat_map(fn {:ok, list} -> list end)

total = length(rows)
IO.puts("#{n} players, #{rounds} rounds: #{total} positions; per 1,000 rounds")

for key <- [
      :games_across_scores,
      :score_distance,
      :refused,
      :refused_strong_claim,
      :float_repeated_within_two_rounds,
      :refused_before,
      :float_repeated_ever
    ] do
  d = for {a, b} <- rows, do: b[key] - a[key]
  mean = Enum.sum(d) / total
  sd = :math.sqrt(Enum.sum(Enum.map(d, &((&1 - mean) ** 2))) / (total - 1))
  sum = fn f -> 1000 * Enum.sum(Enum.map(rows, f)) / total end
  a = sum.(&elem(&1, 0)[key])

  IO.puts(
    "  #{String.pad_trailing(to_string(key), 34)} #{round(a)} -> #{round(sum.(&elem(&1, 1)[key]))}  " <>
      "(#{Float.round(1000 * mean, 1)} +- #{Float.round(1960 * sd / :math.sqrt(total), 1)}); " <>
      "rounds worse #{Enum.count(d, &(&1 > 0))}, better #{Enum.count(d, &(&1 < 0))}"
  )
end
