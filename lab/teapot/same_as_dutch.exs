# Where the Teapot system pairs otherwise than Dutch, is the round as good by
# FIDE's own criteria?
#
#     cd lab
#     mix run teapot/same_as_dutch.exs <players> <rounds> <tournaments>

Code.require_file("tournaments.exs", __DIR__)
alias Ainalrami.Pairing
alias Teapot.Play

[n, rounds, count] = Enum.map(System.argv(), &String.to_integer/1)
rule = [float_memory: :after_c21, colour_memory: :both, bad_luck: true, colour_tie: :lower_white, opposition: true]

pairs_of = fn bracket ->
  bracket.pairs |> Enum.map(fn {a, b} -> Enum.sort([a, b]) end) |> Enum.sort()
end

results =
  700_001..(700_000 + count)
  |> Task.async_stream(
    fn seed ->
      field = Play.field(n, rounds, 200, 100, seed)
      {:ok, history, _} = Play.tournament(rule, field, seed)

      for t <- 1..(rounds - 1) do
        {players, opts} = Play.position(field, Enum.take(history, t))
        dutch = Pairing.pair_next_round(players, opts)
        teapot = Pairing.pair_next_round(players, rule ++ opts)

        opponents = fn pairs -> Enum.sort(Enum.map(pairs, fn {a, b} -> Enum.sort([a, b]) end)) end

        cond do
          Enum.sort(dutch) == Enum.sort(teapot) -> :same_pairing
          opponents.(dutch) == opponents.(teapot) -> :other_colours_only
          true ->
          brackets =
            Enum.zip(
              Pairing.explain_round(players, dutch, opts),
              Pairing.explain_round(players, teapot, opts)
            )

          {d, o} = Enum.find(brackets, fn {d, o} -> pairs_of.(d) != pairs_of.(o) end)

          cond do
            d.rungs != o.rungs -> :worse_or_better_where_they_part
            Enum.all?(brackets, fn {d, o} -> d.rungs == o.rungs end) -> :equal_everywhere
            true -> :equal_where_they_part
          end
        end
      end
    end,
    timeout: :infinity
  )
  |> Enum.flat_map(fn {:ok, list} -> list end)

IO.puts("#{n} players, #{length(results)} rounds: #{inspect(Enum.frequencies(results))}")
