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

engine = fn trf, place ->
  %{players: players, tournament: t} = Ainalrami.Trf.parse(trf)

  opts = [
    expected_rounds: t[:number_of_rounds],
    point_system: t[:point_system],
    initial_colour: t[:initial_colour],
    float_memory: place
  ]

  try do
    {byes, pairs} =
      players |> Ainalrami.Pairing.pair_next_round(opts) |> Enum.split_with(&(elem(&1, 1) == nil))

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
      place = Enum.at([nil, :before_c14, :after_c17, :after_c21], rem(seed, 4))

      variant =
        if place, do: Variant.parse("float_memory_all=#{place}"), else: Variant.baseline()

      n = from + rem(div(seed, 4), to - from + 1)

      spec = %Tournament{
        players: n,
        rounds: min(rounds, n - 2),
        absent: 0.06,
        forfeit: 0.04,
        late: if(rem(seed, 5) == 0 and n > 6, do: 1, else: 0)
      }

      for round <- Tournament.play(spec, pairer, variant, {:agree, seed}).rounds,
          length(round.pos.pool) >= 2 do
        lab =
          case round.result do
            {:ok, r} -> {Enum.sort(r.pairs), r.bye}
            _ -> :none
          end

        {place, lab == engine.(round.trf, place), place != nil and lab != engine.(round.trf, nil)}
      end
    end,
    timeout: :infinity
  )
  |> Enum.flat_map(fn {:ok, list} -> list end)

for {place, list} <- Enum.group_by(results, &elem(&1, 0)) do
  IO.puts(
    "#{String.pad_trailing(if(place, do: inspect(place), else: "FIDE Dutch"), 12)} " <>
      "#{length(list)} rounds, #{Enum.count(list, &(not elem(&1, 1)))} differences, " <>
      "#{Enum.count(list, &elem(&1, 2))} paired otherwise than Dutch"
  )
end
