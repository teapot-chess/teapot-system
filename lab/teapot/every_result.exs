# Not a sample but everything: every tournament a small field can have, whatever the
# results are (no absences). Every round is paired by the engine and again by the
# lab's own pairer, which tries every pairing.
#
#     cd lab
#     mix run teapot/every_result.exs <players> <rounds> <brute | engine>
#
# "engine" leaves the second pairer out and only checks that the round is legal.

Code.require_file("tournaments.exs", __DIR__)
alias AinalramiLab.{Pairer, Variant}
alias AinalramiVerify.Position

[n, rounds, check] = System.argv()
{n, rounds} = {String.to_integer(n), String.to_integer(rounds)}

rules = [
  float_memory: :after_c21,
  colour_memory: :both,
  bad_luck: true,
  colour_tie: :lower_white,
  opposition: true
]

variant =
  Variant.parse(
    "float_memory_all=after_c21+colour_memory=both+bad_luck=on+c524=lower_white+opposition=on"
  )

# Uneven steps, so that no two sums of opponents are alike by accident.
ratings = Map.new(1..n, fn i -> {i, 2400 - 61 * i - rem(i * i * 37, 23)} end)

# One position: the pairing, whether it is right, and all positions it can lead to.
step = fn history, grow? ->
  t = length(history) + 1
  trf = AinalramiVerify.TrfWriter.write(n, history, rounds, ratings: ratings)
  parsed = Ainalrami.Trf.parse(trf)
  opts = [expected_rounds: rounds, initial_colour: parsed.tournament[:initial_colour]]

  pairs =
    try do
      Ainalrami.Pairing.pair_next_round(parsed.players, rules ++ opts)
    rescue
      Ainalrami.Pairing.NoValidPairingError -> :none
    end

  same =
    if check == "brute" do
      position = trf |> AinalramiVerify.Trf.parse() |> Position.build(t)

      case {Pairer.pair(:brute, position, trf, variant), pairs} do
        {{:error, _}, :none} ->
          true

        {_, :none} ->
          false

        {{:error, _}, _} ->
          false

        {{:ok, r}, _} ->
          Enum.sort(r.pairs) == Enum.sort(for({w, b} <- pairs, b != nil, do: {w, b})) and
            r.bye == Enum.find_value(pairs, fn {i, b} -> if b == nil, do: i end)
      end
    end

  if pairs == :none do
    {{:none, same}, []}
  else
    met = for h <- history, {i, {o, _, _}} <- h, o != nil, into: MapSet.new(), do: {i, o}
    byes = for h <- history, {i, {nil, _, _}} <- h, into: MapSet.new(), do: i
    who = Enum.flat_map(pairs, fn {a, b} -> if b, do: [a, b], else: [a] end)

    legal =
      Enum.sort(who) == Enum.to_list(1..n) and
        Enum.all?(pairs, fn {a, b} ->
          if b, do: not MapSet.member?(met, {a, b}), else: a not in byes
        end)

    {games, bye} = Enum.split_with(pairs, &elem(&1, 1))
    start = Map.new(bye, fn {i, nil} -> {i, {nil, nil, "U"}} end)

    next =
      if grow? do
        Enum.reduce(games, [start], fn {w, b}, acc ->
          for h <- acc, {x, y} <- [{"1", "0"}, {"=", "="}, {"0", "1"}] do
            Map.merge(h, %{w => {b, :w, x}, b => {w, :b, y}})
          end
        end)
        |> Enum.map(&(history ++ [&1]))
      else
        []
      end

    {{if(legal, do: :legal, else: :illegal), same}, next}
  end
end

Enum.reduce(1..rounds, [[]], fn t, positions ->
  {micro, {counts, next}} =
    :timer.tc(fn ->
      positions
      |> Stream.chunk_every(50)
      |> Task.async_stream(fn chunk -> Enum.map(chunk, &step.(&1, t < rounds)) end,
        timeout: :infinity,
        ordered: false
      )
      |> Enum.reduce({%{}, []}, fn {:ok, list}, {counts, next} ->
        Enum.reduce(list, {counts, next}, fn {kind, more}, {counts, next} ->
          {Map.update(counts, kind, 1, &(&1 + 1)), more ++ next}
        end)
      end)
    end)

  IO.puts(
    "#{n} players, round #{t} of #{rounds}: #{length(positions)} positions, " <>
      "#{inspect(counts)} (#{Float.round(micro / 1.0e6, 1)} s)"
  )

  next
end)
