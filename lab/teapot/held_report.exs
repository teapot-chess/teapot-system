# Reads what `held.exs` wrote and prints the figures of Mario Held's paper.
#
#     mix run teapot/held_report.exs a.bin [b.bin ...]
#
# Files of the same group, draw share and rating error are taken together.
# "+-" is the 95% margin; for figures over many tournaments at once it comes from
# 25 batches.

defmodule Report do
  def mean(list), do: Enum.sum(list) / length(list)

  def deviation(list) do
    m = mean(list)
    :math.sqrt(mean(Enum.map(list, &((&1 - m) ** 2))))
  end

  def show(x, decimals \\ 2), do: :erlang.float_to_binary(x / 1, decimals: decimals)

  # Dutch, Teapot, difference and margin of a figure worked out per batch.
  def batches(rows, figure, decimals \\ 2) do
    size = max(div(length(rows), 25), 1)
    chunks = rows |> Enum.chunk_every(size, size, :discard)
    differences = for c <- chunks, do: figure.(c, :teapot) - figure.(c, :dutch)
    margin = 2.06 * deviation(differences) / :math.sqrt(max(length(chunks) - 1, 1))
    {a, b} = {figure.(rows, :dutch), figure.(rows, :teapot)}
    line(a, b, b - a, margin, decimals)
  end

  def line(a, b, difference, margin, decimals) do
    star = if abs(difference) > margin, do: " *", else: ""

    "#{String.pad_leading(show(a, decimals), 9)}#{String.pad_leading(show(b, decimals), 9)}" <>
      "#{String.pad_leading(show(difference, decimals), 9)} +- #{show(margin, decimals)}#{star}"
  end

  def put(name, text), do: IO.puts(String.pad_trailing(name, 46) <> text)

  # Average place of every starting number, and how much it moves about.
  def places(lists) do
    lists
    |> Enum.zip_with(& &1)
    |> Enum.map(fn places -> {mean(places), deviation(places)} end)
  end

  def deviation_from_ideal(lists) do
    lists
    |> places()
    |> Enum.with_index(1)
    |> Enum.map(fn {{m, _}, i} -> m - i end)
    |> deviation()
  end

  def correlation(lists) do
    xs = lists |> places() |> Enum.map(&elem(&1, 0))
    ys = Enum.to_list(1..length(xs))
    {mx, my} = {mean(xs), mean(ys)}
    top = Enum.zip_with(xs, ys, &((&1 - mx) * (&2 - my))) |> mean()
    100 * top / (deviation(xs) * deviation(ys))
  end

  def main(files) do
    files
    |> Enum.map(&(&1 |> File.read!() |> :erlang.binary_to_term()))
    |> Enum.group_by(&{&1.group, &1.share, &1.miss})
    |> Enum.sort()
    |> Enum.each(fn {{group, share, miss}, files} ->
      rows = Enum.flat_map(files, & &1.rows)
      drr = Enum.flat_map(files, & &1.drr)
      n = length(hd(rows).dutch.place)
      lists = fn rows, system -> Enum.map(rows, & &1[system].place) end

      IO.puts(
        "\n#{group}: #{n} players, #{length(rows)} tournaments, draws #{share}, rating error #{miss}"
      )

      put("", "    Dutch   Teapot     diff")

      names = [
        order: "pairs of players in the right order, %",
        off: "places away from the ideal, everybody",
        off_top10: "places away from the ideal, best ten",
        best_wins: "the best player wins, %",
        winner_seed: "ideal place of the winner",
        podium_seed: "ideal place of the podium, average",
        podium_true: "true top three on the podium",
        opp_spread: "spread of opponents, same score, Elo",
        opp_hard: "50+ harder opponents, same score, %",
        floated_2: "floated the same way 2x or more, %",
        refused_2: "refused a colour 2x or more, %",
        refused_3: "refused a colour 3x or more, %",
        bar_4: "4 or more on the bar, %",
        bar_0: "nothing on the bar, %",
        across: "games between different scores, %",
        uneven_2: "colours 2 or more out of balance, %",
        same_twice: "same colour twice running, a player"
      ]

      for {key, name} <- names do
        a = Enum.map(rows, & &1.dutch.figures[key])
        b = Enum.map(rows, & &1.teapot.figures[key])
        d = Enum.zip_with(a, b, &(&2 - &1))
        put(name, line(mean(a), mean(b), mean(d), 1.96 * deviation(d) / :math.sqrt(length(d)), 2))
      end

      IO.puts("-- as in the paper")

      put(
        "deviation of the average place from the ideal",
        batches(rows, &deviation_from_ideal(lists.(&1, &2)))
      )

      put("correlation of average place and seed, %", batches(rows, &correlation(lists.(&1, &2))))

      put(
        "spread of a player's place, average",
        batches(rows, fn r, s ->
          r |> lists.(s) |> places() |> Enum.map(&elem(&1, 1)) |> mean()
        end)
      )

      put(
        "spread of a player's place, first ten",
        batches(rows, fn r, s ->
          r |> lists.(s) |> places() |> Enum.take(10) |> Enum.map(&elem(&1, 1)) |> mean()
        end)
      )

      for i <- [1, 2, 3, 10] do
        put(
          "average place of number #{i}",
          batches(rows, fn r, s -> r |> lists.(s) |> Enum.map(&Enum.at(&1, i - 1)) |> mean() end)
        )
      end

      half = div(n, 2)

      put(
        "jump in place at the middle of the list",
        batches(rows, fn r, s ->
          p = r |> lists.(s) |> places() |> Enum.map(&elem(&1, 0))
          Enum.at(p, half) - Enum.at(p, half - 1)
        end)
      )

      if drr != [] do
        put(
          "double round robin (#{length(drr)})",
          "  deviation #{show(deviation_from_ideal(drr))}, correlation #{show(correlation(drr))}, spread #{show(drr |> places() |> Enum.map(&elem(&1, 1)) |> mean())}"
        )
      end

      # The podium without tie-breaks: only the winner, the first two, all three, nobody.
      podium = fn r, s, kind ->
        100 *
          Enum.count(r, fn row ->
            [a, b, c, d | _] = row[s].score |> Enum.sort(:desc)

            kind ==
              cond do
                a == b -> :none
                b == c -> :first
                c == d -> :two
                true -> :all
              end
          end) / length(r)
      end

      for {kind, name} <- [
            first: "only the winner clear",
            two: "first and second clear",
            all: "whole podium clear",
            none: "tie-break decides the winner"
          ] do
        put(name <> ", %", batches(rows, &podium.(&1, &2, kind)))
      end

      IO.puts(
        "-- by final score: how often it occurs %, average opponents, spread of the opponents"
      )

      for score <- [18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4] do
        cells =
          for s <- [:dutch, :teapot] do
            aros =
              for row <- rows,
                  do: for({p, a} <- Enum.zip(row[s].score, row[s].aro), p == score, do: a)

            all = List.flatten(aros)
            often = 100 * Enum.count(aros, &(&1 != [])) / length(rows)

            if length(all) < 100,
              do: "#{show(often, 1)} (few)",
              else: "#{show(often, 1)}  #{show(mean(all), 0)}  #{show(deviation(all), 1)}"
          end

        put("  #{show(score / 2, 1)}", Enum.map_join(cells, "", &String.pad_trailing(&1, 26)))
      end
    end)
  end
end

Report.main(System.argv())
