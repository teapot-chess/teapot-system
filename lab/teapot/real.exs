# Real tournaments paired again: every round from its real position, and then the
# same fields, with the same comings and goings, played on with made-up results.
#
#     cd lab
#     DIR=<folder with .trf files> REPS=100 mix run teapot/real.exs
#
# Reads the TRF files Lichess gives for its Swiss tournaments (fixed columns).

Code.require_file("tournaments.exs", __DIR__)
alias Teapot.{Field, Luck}

teapot = [
  float_memory: :after_c21,
  colour_memory: :both,
  bad_luck: true,
  colour_tie: :lower_white,
  opposition: true
]

systems = [dutch: [], teapot: teapot]
files = Path.wildcard(System.get_env("DIR", ".") <> "/*.trf") |> Enum.sort()

if files == [] do
  IO.puts(:stderr, "No .trf files found. Give their folder: DIR=<folder> mix run teapot/real.exs")
  System.halt(1)
end

mean = fn
  [] -> 0.0
  l -> Enum.sum(l) / length(l)
end

# Fixed columns: rank 5-8, rating 49-52, points 81-84, then ten columns a round.
read = fn path ->
  lines = path |> File.read!() |> String.split("\n", trim: true)

  val = fn code ->
    Enum.find_value(lines, fn l ->
      if String.starts_with?(l, code <> " "), do: l |> String.slice(4..-1//1) |> String.trim()
    end)
  end

  rounds = String.to_integer(val.("XXR"))

  players =
    for "001" <> _ = l <- lines do
      rank = l |> String.slice(4, 4) |> String.trim() |> String.to_integer()
      rating = l |> String.slice(48, 4) |> String.trim() |> String.to_integer()
      points = l |> String.slice(80, 4) |> String.trim() |> String.to_float()

      games =
        for r <- 1..rounds do
          case l |> String.slice(91 + 10 * (r - 1) - 2, 10) |> String.split() do
            [o, c, x] -> {String.to_integer(o), String.to_atom(c), x}
            [x] -> {nil, nil, x}
            [] -> {nil, nil, "-"}
          end
        end

      {rank, rating, points, games}
    end

  n = length(players)

  history =
    for r <- 0..(rounds - 1),
        do:
          Map.new(players, fn {i, _, _, g} ->
            {o, c, x} = Enum.at(g, r)
            {i, {o, c, if(o == nil and x == "-", do: "Z", else: x)}}
          end)

  %{
    id: Path.basename(path, ".trf"),
    n: n,
    rounds: rounds,
    history: history,
    ratings: Map.new(players, fn {i, r, _, _} -> {i, r} end),
    points: Map.new(players, fn {i, _, p, _} -> {i, p} end),
    initial: if(val.("XXC") =~ "black", do: :b, else: :w)
  }
end

tours = Enum.map(files, read)

IO.inspect(
  tours
  |> Enum.flat_map(
    &Enum.flat_map(&1.history, fn h -> for {_, {o, _, x}} <- h, do: {o != nil, x} end)
  )
  |> Enum.frequencies(),
  label: "codes"
)

# Every file read right? Points add up and both players tell the same game.
for t <- tours do
  st = Field.state(t.n, t.history)
  bad = for {i, p} <- st, p.score / 2 != t.points[i], do: i

  odd =
    for h <- t.history,
        {i, {o, c, x}} <- h,
        o != nil,
        {^i, c2, y} = h[o],
        c == c2 or {x, y} not in [{"1", "0"}, {"0", "1"}, {"=", "="}, {"+", "-"}, {"-", "+"}],
        do: i

  if bad != [] or odd != [],
    do: IO.puts("#{t.id}: points differ #{length(bad)}, games not mutual #{length(odd)}")
end

absent = fn h -> for {i, {nil, _, x}} <- h, x != "U", into: %{}, do: {i, {nil, nil, x}} end

pair = fn t, before, away, extra ->
  hist = before ++ if(away == %{}, do: [], else: [away])

  parsed =
    t.n
    |> AinalramiVerify.TrfWriter.write(hist, t.rounds,
      ratings: t.ratings,
      initial_colour: t.initial
    )
    |> Ainalrami.Trf.parse()

  try do
    {:ok,
     Ainalrami.Pairing.pair_next_round(
       parsed.players,
       extra ++ [expected_rounds: t.rounds, initial_colour: parsed.tournament[:initial_colour]]
     )}
  rescue
    e in Ainalrami.Pairing.NoValidPairingError -> {:none, e}
  end
end

# earlier refusals, counted the same way for every system
refusals = fn t, before ->
  {_, count} =
    Enum.reduce(Enum.with_index(before), {[], %{}}, fn {h, _}, {past, count} ->
      st = Field.state(t.n, past)

      count =
        Enum.reduce(h, count, fn {i, {o, c, _}}, acc ->
          if o != nil and Field.due(st[i]) not in [nil, c],
            do: Map.update(acc, i, 1, &(&1 + 1)),
            else: acc
        end)

      {past ++ [h], count}
    end)

  count
end

# 1. Every real round, paired again from the real position.
jobs = for t <- tours, r <- 1..t.rounds, do: {t, r}

res =
  jobs
  |> Task.async_stream(
    fn {t, r} ->
      h = Enum.at(t.history, r - 1)
      before = Enum.take(t.history, r - 1)
      away = absent.(h)
      here = for {i, _} <- h, not is_map_key(away, i), do: i

      if length(here) < 2,
        do: nil,
        else:
          (
            st = Field.state(t.n, before)
            had = refusals.(t, before)

            real =
              Enum.uniq(
                for {i, {o, c, x}} <- h,
                    o != nil or x == "U",
                    do: if(o == nil, do: {i, nil}, else: if(c == :w, do: {i, o}, else: {o, i}))
              )

            judge = fn pairs ->
              games = for {a, b} when b != nil <- pairs, do: {a, b}

              who =
                pairs
                |> Enum.flat_map(fn
                  {a, nil} -> [a]
                  {a, b} -> [a, b]
                end)
                |> Enum.sort()

              refused =
                for {a, b} <- games,
                    {i, c} <- [{a, :w}, {b, :b}],
                    Field.due(st[i]) not in [nil, c],
                    do: i

              downs =
                for {a, b} <- games,
                    st[a].score != st[b].score,
                    {i, j} = if(st[a].score > st[b].score, do: {a, b}, else: {b, a}),
                    do: {i, j}

              %{
                complete: who == Enum.sort(here),
                rematch: Enum.count(games, fn {a, b} -> b in st[a].opponents end),
                games: length(games),
                across: length(downs),
                gap: Enum.sum(for {i, j} <- downs, do: st[i].score - st[j].score) / 2,
                refused: length(refused),
                refused_again: Enum.count(refused, &(Map.get(had, &1, 0) > 0)),
                floated_again:
                  Enum.count(downs, fn {i, _} -> :down in st[i].floats end) +
                    Enum.count(downs, fn {_, j} -> :up in st[j].floats end)
              }
            end

            out =
              Map.new(systems, fn {name, extra} ->
                {us, a} = :timer.tc(fn -> pair.(t, before, away, extra) end)

                {name,
                 case a do
                   {:ok, p} -> {Enum.sort(p), judge.(p), us / 1000}
                   {:none, _} -> nil
                 end}
              end)

            {t.id, r, real |> Enum.sort(), judge.(real), out}
          )
    end,
    timeout: :infinity
  )
  |> Enum.map(&elem(&1, 1))
  |> Enum.reject(&is_nil/1)

ok = Enum.filter(res, fn {_, _, _, _, o} -> o.dutch != nil and o.teapot != nil end)
IO.puts("\n1. rounds #{length(res)}, both systems paired #{length(ok)}")

IO.puts(
  "  no pairing: " <>
    inspect(
      for {id, r, _, _, o} <- res,
          o.dutch == nil or o.teapot == nil,
          do: {id, r, o.dutch == nil, o.teapot == nil}
    )
)

IO.puts(
  "  same as Lichess's own pairing (who meets whom): " <>
    inspect(
      for s <- [:dutch, :teapot],
          do:
            {s,
             Enum.count(ok, fn {_, _, real, _, o} ->
               norm = fn ps ->
                 Enum.sort(
                   Enum.map(ps, fn
                     {a, nil} -> {a, nil}
                     {a, b} -> {min(a, b), max(a, b)}
                   end)
                 )
               end

               norm.(real) == norm.(elem(o[s], 0))
             end)}
    )
)

IO.puts(
  "  dutch and teapot the same: #{Enum.count(ok, fn {_, _, _, _, o} -> elem(o.dutch, 0) == elem(o.teapot, 0) end)}"
)

for key <- [:games, :rematch, :across, :gap, :refused, :refused_again, :floated_again],
    do:
      IO.puts(
        "  #{key}: lichess #{Enum.sum(for {_, _, _, j, _} <- ok, do: j[key])}, dutch #{Enum.sum(for {_, _, _, _, o} <- ok, do: elem(o.dutch, 1)[key])}, teapot #{Enum.sum(for {_, _, _, _, o} <- ok, do: elem(o.teapot, 1)[key])}"
      )

for {id, r, _, _, o} <- ok, s <- [:dutch, :teapot], {a, b} when b != nil <- elem(o[s], 0) do
  t = Enum.find(tours, &(&1.id == id))

  for {h, q} <- Enum.with_index(Enum.take(t.history, r - 1), 1),
      elem(h[a], 0) == b,
      do:
        IO.puts(
          "  met before: #{id} round #{r} #{s} #{a}-#{b}, first in round #{q}: #{elem(h[a], 2)} #{elem(h[b], 2)}"
        )
end

IO.puts(
  "  complete: " <>
    inspect(
      for s <- [:dutch, :teapot],
          do: Enum.all?(ok, fn {_, _, _, _, o} -> elem(o[s], 1).complete end)
    )
)

IO.puts(
  "  slowest ms: " <>
    inspect(
      for s <- [:dutch, :teapot],
          do:
            {s, ok |> Enum.map(fn {_, _, _, _, o} -> elem(o[s], 2) end) |> Enum.max() |> round()}
    )
)

# 2. The real field with the real comings and goings, played on with made-up results.
result = fn t, seed, r, w, b ->
  e = 1 / (1 + :math.pow(10, (t.ratings[b] - t.ratings[w] - 35) / 400))
  d = 0.3 * min(e, 1 - e)
  {lo, hi} = {min(w, b), max(w, b)}
  u = Luck.uniform({seed, r, lo, hi})
  win = if(lo == w, do: e, else: 1 - e) - d / 2

  {x, y} =
    cond do
      u < win -> {"1", "0"}
      u < win + d -> {"=", "="}
      true -> {"0", "1"}
    end

  if lo == w, do: {x, y}, else: {y, x}
end

reps = String.to_integer(System.get_env("REPS"))

runs =
  for(t <- tours, k <- 1..reps, do: {t, k})
  |> Task.async_stream(
    fn {t, k} ->
      Map.new(systems, fn {name, extra} ->
        out =
          Enum.reduce_while(1..t.rounds, [], fn r, hist ->
            away = absent.(Enum.at(t.history, r - 1))

            if t.n - map_size(away) < 2,
              do: {:cont, hist ++ [away]},
              else:
                (case pair.(t, hist, away, extra) do
                   {:none, _} ->
                     {:halt, nil}

                   {:ok, ps} ->
                     {:cont,
                      hist ++
                        [
                          Enum.reduce(ps, away, fn
                            {a, nil}, g ->
                              Map.put(g, a, {nil, nil, "U"})

                            {w, b}, g ->
                              {x, y} = result.(t, {t.id, k}, r, w, b)
                              Map.merge(g, %{w => {b, :w, x}, b => {w, :b, y}})
                          end)
                        ]}
                 end)
          end)

        {name,
         if(out == nil,
           do: nil,
           else:
             (
               st = Field.state(t.n, out)
               ref = refusals.(t, out)

               parsed =
                 t.n
                 |> AinalramiVerify.TrfWriter.write(out, t.rounds,
                   ratings: t.ratings,
                   initial_colour: t.initial
                 )
                 |> Ainalrami.Trf.parse()

               bar = Ainalrami.Pairing.bad_luck(parsed.players)
               # floats in games only, players with at least four games
               reg = for {i, p} <- st, length(p.opponents) >= 4, do: i

               way = fn i, w ->
                 Enum.count(out |> Enum.reverse() |> Enum.zip(st[i].floats), fn {h, f} ->
                   elem(h[i], 0) != nil and f == w
                 end)
               end

               sh = fn f -> 100 * Enum.count(reg, f) / max(length(reg), 1) end

               aro =
                 Map.new(reg, fn i -> {i, mean.(for o <- st[i].opponents, do: t.ratings[o])} end)

               dev =
                 for {_, [_, _ | _] = g} <- Enum.group_by(reg, &st[&1].score),
                     m = mean.(Enum.map(g, &aro[&1])),
                     i <- g,
                     do: aro[i] - m

               %{
                 refused_2: sh.(&(Map.get(ref, &1, 0) >= 2)),
                 floated_2: sh.(&(max(way.(&1, :down), way.(&1, :up)) >= 2)),
                 bar_4: sh.(&(bar[&1].total >= 4)),
                 harder_50: 100 * Enum.count(dev, &(&1 > 50)) / max(length(reg), 1),
                 spread: :math.sqrt(mean.(Enum.map(dev, &(&1 * &1)))),
                 uneven_2: sh.(&(abs(st[&1].difference) >= 2)),
                 across:
                   100 * Enum.sum(for i <- 1..t.n, f <- [:down], do: way.(i, f)) /
                     max(Enum.sum(for {_, p} <- st, do: length(p.opponents)) / 2, 1)
               }
             )
         )}
      end)
      |> Map.put(:id, t.id)
    end,
    timeout: :infinity
  )
  |> Enum.map(&elem(&1, 1))

good = Enum.filter(runs, &(&1.dutch != nil and &1.teapot != nil))

IO.puts(
  "\n2. #{length(tours)} real fields x #{reps}: #{length(good)} played by both; stuck: dutch #{Enum.count(runs, &(&1.dutch == nil))}, teapot #{Enum.count(runs, &(&1.teapot == nil))}"
)

present = fn t -> mean.(for h <- t.history, do: t.n - map_size(absent.(h))) end
IO.puts("  present a round: " <> Enum.map_join(tours, ", ", &"#{&1.n}->#{round(present.(&1))}"))
large = for t <- tours, present.(t) >= 30, into: MapSet.new(), do: t.id

for {label, keep} <- [
      {"all", fn _ -> true end},
      {"30 or more present", &MapSet.member?(large, &1)},
      {"fewer", &(not MapSet.member?(large, &1))}
    ] do
  by = good |> Enum.filter(&keep.(&1.id)) |> Enum.group_by(& &1.id)
  IO.puts(" #{label}: #{map_size(by)} fields")

  for key <- [:refused_2, :floated_2, :bar_4, :harder_50, :spread, :uneven_2, :across] do
    per =
      for {_, g} <- by,
          do: {mean.(Enum.map(g, & &1.dutch[key])), mean.(Enum.map(g, & &1.teapot[key]))}

    d = Enum.map(per, fn {a, b} -> b - a end)
    m = mean.(d)
    sd = :math.sqrt(Enum.sum(Enum.map(d, &((&1 - m) ** 2))) / (length(d) - 1))

    IO.puts(
      "  #{key}: dutch #{Float.round(mean.(Enum.map(per, &elem(&1, 0))), 2)}, teapot #{Float.round(mean.(Enum.map(per, &elem(&1, 1))), 2)}, diff #{Float.round(m, 2)} +- #{Float.round(2.09 * sd / :math.sqrt(length(d)), 2)}; better in #{Enum.count(d, &(&1 < 0))} of #{length(d)} fields"
    )
  end
end
