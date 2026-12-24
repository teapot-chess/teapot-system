# Pairs who must not meet (`:forbidden_pairs`, not a FIDE rule), with all five rules:
# the engine against the lab's own pairers, on positions from tournaments with
# absences, forfeits and late entries. A tenth to a half of the players are in one.
#
#     cd lab
#     mix run teapot/forbidden.exs <players from> <to> <rounds> <seconds> <brute | hybrid>

alias AinalramiLab.{Pairer, Tournament, Variant}

{numbers, [pairer]} = Enum.split(System.argv(), 4)
[from, to, rounds, seconds] = Enum.map(numbers, &String.to_integer/1)
pairer = Map.fetch!(%{"brute" => :brute, "hybrid" => :hybrid}, pairer)

variant =
  Variant.parse(
    "float_memory_all=after_c21+colour_memory=both+bad_luck=on+c524=lower_white+opposition=on"
  )

rules = [
  float_memory: :after_c21,
  colour_memory: :both,
  bad_luck: true,
  colour_tie: :lower_white,
  opposition: true
]

engine = fn trf, forbidden ->
  %{players: players, tournament: t} = Ainalrami.Trf.parse(trf)

  opts = [
    expected_rounds: t[:number_of_rounds],
    point_system: t[:point_system],
    initial_colour: t[:initial_colour],
    forbidden_pairs: forbidden
  ]

  try do
    {byes, pairs} =
      players
      |> Ainalrami.Pairing.pair_next_round(rules ++ opts)
      |> Enum.split_with(&(elem(&1, 1) == nil))

    {Enum.sort(pairs), Enum.find_value(byes, fn {x, _} -> x end)}
  rescue
    Ainalrami.Pairing.NoValidPairingError -> :none
  end
end

draw = fn term, n -> :erlang.phash2(term, n) end

forbidden = fn n, seed, round ->
  for i <- 1..max(div(n * (1 + draw.({seed, round, :share}, 5)), 20), 1),
      a = 1 + draw.({seed, round, i, :a}, n),
      b = 1 + draw.({seed, round, i, :b}, n),
      a != b,
      do: [a, b]
end

stop = System.monotonic_time(:millisecond) + seconds * 1000

results =
  Stream.iterate(1, &(&1 + 1))
  |> Stream.take_while(fn _ -> System.monotonic_time(:millisecond) < stop end)
  |> Task.async_stream(
    fn seed ->
      n = from + rem(seed, to - from + 1)

      spec = %Tournament{
        players: n,
        rounds: min(rounds, n - 2),
        absent: 0.06,
        forfeit: 0.04,
        late: if(rem(seed, 5) == 0 and n > 6, do: 1, else: 0),
        listed: Map.new(1..n, &{&1, 1000 + draw.({seed, :rating, &1}, 1700)})
      }

      for round <- Tournament.play(spec, pairer, variant, {:forbidden, seed}).rounds,
          length(round.pos.pool) >= 2 do
        pairs = forbidden.(n, seed, round.round)

        met =
          for [a, b] <- pairs, {x, y} <- [{a, b}, {b, a}], reduce: %{} do
            met -> Map.update(met, x, MapSet.new([y]), &MapSet.put(&1, y))
          end

        players =
          Map.new(round.pos.players, fn {rank, p} ->
            {rank, Map.put(p, :forbidden, met[rank] || MapSet.new())}
          end)

        lab =
          case Pairer.pair(pairer, %{round.pos | players: players}, round.trf, variant) do
            {:ok, r} -> {Enum.sort(r.pairs), r.bye}
            _ -> :none
          end

        with_them = engine.(round.trf, pairs)
        {lab == with_them, with_them != engine.(round.trf, []), with_them == :none}
      end
    end,
    timeout: :infinity
  )
  |> Enum.flat_map(fn {:ok, list} -> list end)

IO.puts(
  "#{from} to #{to} players: #{length(results)} rounds, " <>
    "#{Enum.count(results, &(not elem(&1, 0)))} differences; the forbidden pairs changed " <>
    "#{Enum.count(results, &elem(&1, 1))}, #{Enum.count(results, &elem(&1, 2))} could not be paired"
)
