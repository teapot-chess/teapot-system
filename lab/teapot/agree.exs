# The engine against the lab's own pairers with the same rule, round by round, on
# tournaments with absences, forfeits and late entries.
#
#     cd lab
#     mix run teapot/agree.exs <players from> <to> <rounds> <seconds> <brute | hybrid>
#     mix run teapot/agree.exs 5 9 6 25 brute

alias AinalramiLab.{Tournament, Variant}

{numbers, [pairer]} = Enum.split(System.argv(), 4)
[from, to, rounds, seconds] = Enum.map(numbers, &String.to_integer/1)
pairer = Map.fetch!(%{"brute" => :brute, "hybrid" => :hybrid}, pairer)

# What the engine and the lab are asked for, by turns.
systems = [
  {"FIDE Dutch", [], "baseline"},
  {"floats", [float_memory: :after_c21], "float_memory_all=after_c21"},
  {"colours", [colour_memory: :both], "colour_memory=both"},
  {"the bar only", [bad_luck: true], "bad_luck=on"},
  {"lower gets White", [colour_tie: :lower_white], "c524=lower_white"},
  {"opponents", [opposition: true], "opposition=on"},
  {"Teapot",
   [float_memory: :after_c21, colour_memory: :both, bad_luck: true, colour_tie: :lower_white, opposition: true],
   "float_memory_all=after_c21+colour_memory=both+bad_luck=on+c524=lower_white+opposition=on"},
  {"Teapot",
   [float_memory: :after_c21, colour_memory: :both, bad_luck: true, colour_tie: :lower_white, opposition: true],
   "float_memory_all=after_c21+colour_memory=both+bad_luck=on+c524=lower_white+opposition=on"}
]

# Two files in three show ratings in no order at all, one player in seven without.
listed = fn seed, n ->
  if rem(seed, 3) != 0 do
    Map.new(1..n, fn rank ->
      x = :erlang.phash2({seed, :rating, rank}, 1_000_000)
      {rank, if(rem(x, 7) == 0, do: 0, else: 1000 + rem(x, 1700))}
    end)
  end
end

who_meets_whom = fn
  {pairs, bye} -> {pairs |> Enum.map(fn {a, b} -> {min(a, b), max(a, b)} end) |> Enum.sort(), bye}
  :none -> :none
end

engine = fn trf, extra ->
  %{players: players, tournament: t} = Ainalrami.Trf.parse(trf)

  opts = [
    expected_rounds: t[:number_of_rounds],
    point_system: t[:point_system],
    initial_colour: t[:initial_colour]
  ]

  try do
    {byes, pairs} =
      players |> Ainalrami.Pairing.pair_next_round(extra ++ opts) |> Enum.split_with(&(elem(&1, 1) == nil))

    {Enum.sort(pairs), Enum.find_value(byes, fn {x, _} -> x end)}
  rescue
    Ainalrami.Pairing.NoValidPairingError -> :none
  end
end

stop = System.monotonic_time(:millisecond) + seconds * 1000

results =
  Stream.iterate(1, &(&1 + 1))
  |> Stream.take_while(fn _ -> System.monotonic_time(:millisecond) < stop end)
  |> Task.async_stream(
    fn seed ->
      {name, extra, variant} = Enum.at(systems, rem(seed, 8))
      variant = Variant.parse(variant)
      n = from + rem(div(seed, 8), to - from + 1)

      spec = %Tournament{
        players: n,
        rounds: min(rounds, n - 2),
        absent: 0.06,
        forfeit: 0.04,
        late: if(rem(seed, 5) == 0 and n > 6, do: 1, else: 0),
        listed: listed.(seed, n)
      }

      for round <- Tournament.play(spec, pairer, variant, {:agree, seed}).rounds,
          length(round.pos.pool) >= 2 do
        lab =
          case round.result do
            {:ok, r} -> {Enum.sort(r.pairs), r.bye}
            _ -> :none
          end

        dutch = engine.(round.trf, [])

        %{players: players, tournament: t} = Ainalrami.Trf.parse(round.trf)

        for {rank, luck} <- Ainalrami.Pairing.bad_luck(players, point_system: t[:point_system]),
            luck.total != AinalramiLab.Rules.bar(round.pos, rank),
            do: raise("seed #{seed}, player #{rank}: the bars differ")

        {name, lab == engine.(round.trf, extra), who_meets_whom.(lab) != who_meets_whom.(dutch),
         lab != dutch}
      end
    end,
    timeout: :infinity
  )
  |> Enum.flat_map(fn {:ok, list} -> list end)

for {name, list} <- Enum.group_by(results, &elem(&1, 0)) do
  IO.puts(
    "#{String.pad_trailing(name, 21)} " <>
      "#{length(list)} rounds, #{Enum.count(list, &(not elem(&1, 1)))} differences, " <>
      "#{Enum.count(list, &elem(&1, 2))} with other opponents than Dutch, " <>
      "#{Enum.count(list, &(elem(&1, 3) and not elem(&1, 2)))} with other colours only"
  )
end
