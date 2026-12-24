# Does the best player win more often? Only that and the order, on Mario Held's
# three fields, with seeds `held.exs` has not used.
#
#     cd lab
#     mix run teapot/best_wins.exs <A|B|C> <tournaments> <first seed>

[group, count, first] = System.argv()
System.argv([])
Code.require_file("held.exs", __DIR__)
{count, first} = {String.to_integer(count), String.to_integer(first)}
keys = [:best_wins, :winner_seed, :podium_true, :order, :off_top10]

rows =
  first..(first + count - 1)
  |> Task.async_stream(
    fn i ->
      seed = {:held, group, i}
      field = Held.field(group, 0, seed)

      [dutch, teapot] =
        for {_, extra} <- Held.systems() do
          played = Held.play(extra, field, 1.0, seed)
          Map.take(Held.measure(field, played, seed).figures, keys)
        end

      {dutch, teapot}
    end,
    timeout: :infinity,
    ordered: false
  )
  |> Enum.map(fn {:ok, row} -> row end)

n = length(rows)

for key <- keys do
  d = for {a, b} <- rows, do: b[key] - a[key]
  mean = Enum.sum(d) / n
  sd = :math.sqrt(Enum.sum(Enum.map(d, &((&1 - mean) ** 2))) / (n - 1))
  avg = fn f -> Float.round(Enum.sum(Enum.map(rows, f)) / n, 3) end

  IO.puts(
    "#{group} #{n} #{key}: #{avg.(&elem(&1, 0)[key])} -> #{avg.(&elem(&1, 1)[key])}, " <>
      "#{Float.round(mean / 1, 3)} +- #{Float.round(1.96 * sd / :math.sqrt(n), 3)}"
  )
end
