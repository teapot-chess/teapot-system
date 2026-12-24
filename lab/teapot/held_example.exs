# Mario Held's worked example (14 players, 6 rounds, "Tournament development with
# the FIDE (Dutch) System", 2016 rules): every round paired again from his own
# position, by FIDE Dutch (2026) and by the Teapot system.
#
#     cd lab && mix run teapot/held_example.exs

ratings =
  [2500, 2500, 2400, 2400, 2350, 2300, 2250, 2250, 2150, 2150, 2100, 2100, 2050, 2000]
  |> Enum.with_index(1)
  |> Map.new(fn {r, i} -> {i, r} end)

# {white, black, result for white, result for black}; "Z": asked not to play,
# "U": the bye, "+" and "-": a forfeit.
rounds = [
  {[
     {1, 8, "1", "0"},
     {9, 2, "0", "1"},
     {3, 10, "1", "0"},
     {11, 4, "=", "="},
     {5, 12, "1", "0"},
     {13, 6, "0", "1"},
     {7, 14, "1", "0"}
   ], %{}},
  {[
     {5, 1, "1", "0"},
     {2, 7, "1", "0"},
     {6, 3, "=", "="},
     {4, 9, "1", "0"},
     {8, 11, "0", "1"},
     {10, 13, "1", "0"}
   ], %{12 => "Z", 14 => "U"}},
  {[
     {2, 5, "=", "="},
     {3, 4, "=", "="},
     {11, 6, "-", "+"},
     {14, 1, "0", "1"},
     {7, 10, "1", "0"},
     {12, 8, "=", "="},
     {9, 13, "1", "0"}
   ], %{}},
  {[
     {6, 2, "0", "1"},
     {4, 5, "=", "="},
     {1, 3, "1", "0"},
     {11, 7, "1", "0"},
     {10, 14, "=", "="},
     {8, 9, "=", "="},
     {13, 12, "1", "0"}
   ], %{}},
  {[
     {2, 1, "=", "="},
     {5, 11, "1", "0"},
     {4, 6, "=", "="},
     {3, 7, "0", "1"},
     {9, 10, "0", "1"},
     {14, 12, "1", "0"},
     {13, 8, "0", "1"}
   ], %{}},
  {[
     {2, 4, "=", "="},
     {7, 5, "=", "="},
     {1, 6, "1", "0"},
     {11, 14, "0", "1"},
     {10, 8, "0", "1"},
     {3, 13, "1", "0"},
     {12, 9, "=", "="}
   ], %{}}
]

teapot = [
  float_memory: :after_c21,
  colour_memory: :both,
  bad_luck: true,
  colour_tie: :lower_white,
  opposition: true
]

history =
  for {games, byes} <- rounds do
    played = for {w, b, x, y} <- games, g <- [{w, {b, :w, x}}, {b, {w, :b, y}}], into: %{}, do: g
    Enum.into(byes, played, fn {i, code} -> {i, {nil, nil, code}} end)
  end

pair = fn t, extra ->
  {_, byes} = Enum.at(rounds, t - 1)
  absent = for {i, "Z"} <- byes, into: %{}, do: {i, {nil, nil, "Z"}}
  before = Enum.take(history, t - 1) ++ if(absent == %{}, do: [], else: [absent])

  parsed =
    14
    |> AinalramiVerify.TrfWriter.write(before, 6, ratings: ratings, initial_colour: :w)
    |> Ainalrami.Trf.parse()

  Ainalrami.Pairing.pair_next_round(
    parsed.players,
    extra ++ [expected_rounds: 6, initial_colour: parsed.tournament[:initial_colour]]
  )
end

text = fn pairs ->
  pairs
  |> Enum.sort()
  |> Enum.map_join("  ", fn
    {i, nil} -> "#{i}-bye"
    {w, b} -> "#{w}-#{b}"
  end)
end

for t <- 1..6 do
  {games, byes} = Enum.at(rounds, t - 1)
  his = for({w, b, _, _} <- games, do: {w, b}) ++ for({i, "U"} <- byes, do: {i, nil})
  dutch = pair.(t, [])
  ours = pair.(t, teapot)
  same = fn pairs -> if Enum.sort(pairs) == Enum.sort(his), do: "same", else: "DIFFERENT" end

  IO.puts("""
  Round #{t}
    Held    #{text.(his)}
    Dutch   #{text.(dutch)}  #{same.(dutch)}
    Teapot  #{text.(ours)}  #{same.(ours)}
  """)
end
