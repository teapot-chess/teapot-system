defmodule Teapot.Test.Tournament do
  @moduledoc """
  Tournaments for the tests, with absences, forfeits and players without a rating.
  Everything follows from the seed.
  """

  @doc "The players before every round, paired by `pair` in between."
  def positions(n, rounds, seed, pair) do
    start =
      for rank <- 1..n do
        rating = if chance({seed, :rated, rank}) < 0.1, do: 0, else: 2600 - 10 * rank
        %{rank: rank, points: 0.0, rating: rating, games: []}
      end

    {positions, _} =
      Enum.map_reduce(1..rounds, start, fn round, players ->
        players = Enum.map(players, &maybe_away(&1, seed, round))
        {players, play(players, pair.(players), seed, round)}
      end)

    positions
  end

  # An absence is known before the round is paired: the game is there already.
  defp maybe_away(player, seed, round) do
    if round > 1 and chance({seed, :away, round, player.rank}) < 0.06,
      do: add(player, nil, nil, "Z"),
      else: player
  end

  defp play(players, pairs, seed, round) do
    games =
      for {white, black} <- pairs, reduce: %{} do
        games when black == nil ->
          Map.put(games, white, {nil, nil, "U"})

        games ->
          x = chance({seed, :game, round, min(white, black), max(white, black)})

          {a, b} =
            cond do
              x < 0.04 -> {"+", "-"}
              x < 0.4 -> {"1", "0"}
              x < 0.65 -> {"=", "="}
              true -> {"0", "1"}
            end

          games |> Map.put(white, {black, "w", a}) |> Map.put(black, {white, "b", b})
      end

    Enum.map(players, fn player ->
      case games[player.rank] do
        nil -> player
        {opponent, colour, result} -> add(player, opponent, colour, result)
      end
    end)
  end

  defp add(player, opponent, colour, result) do
    points = %{"1" => 1.0, "+" => 1.0, "U" => 1.0, "=" => 0.5}
    game = %{opponent_rank: opponent, colour: colour, result: result}

    %{
      player
      | points: player.points + Map.get(points, result, 0.0),
        games: player.games ++ [game]
    }
  end

  defp chance(term), do: :erlang.phash2(term, 1_000_000) / 1_000_000
end
