# Whole simulated tournaments, so that two systems can be compared on the same
# players with the same luck. Loaded by the other scripts in this folder.
# Scores are half-points throughout, as in the lab.

defmodule Teapot.Luck do
  @moduledoc "Chance that depends on its question only, so every system meets the same luck."

  def uniform(term) do
    <<x::unsigned-64, _::binary>> = :crypto.hash(:sha256, :erlang.term_to_binary(term))
    x / 18_446_744_073_709_551_616
  end

  def normal(term) do
    :math.sqrt(-2 * :math.log(1 - uniform({term, 1}))) *
      :math.cos(2 * :math.pi() * uniform({term, 2}))
  end
end

defmodule Teapot.Field do
  @moduledoc "What the games so far say about everybody."

  # `history` is a list of rounds, each `rank => {opponent | nil, :w | :b | nil, code}`.
  # `floats` holds the newest round first.
  def state(n, history) do
    start =
      Map.new(1..n, fn rank ->
        {rank, %{rank: rank, score: 0, colours: [], difference: 0, opponents: [], floats: []}}
      end)

    Enum.reduce(history, start, fn round, state ->
      Map.new(state, fn {rank, player} -> {rank, after_round(player, round[rank], state)} end)
    end)
  end

  defp after_round(player, nil, _state), do: %{player | floats: [nil | player.floats]}

  defp after_round(player, {nil, _, code}, _state) do
    way = if points(code) > 0, do: :down
    %{player | score: player.score + points(code), floats: [way | player.floats]}
  end

  defp after_round(player, {opponent, colour, code}, state) do
    theirs = state[opponent].score

    way =
      cond do
        player.score > theirs -> :down
        player.score < theirs -> :up
        true -> nil
      end

    %{
      player
      | score: player.score + points(code),
        colours: [colour | player.colours],
        difference: player.difference + if(colour == :w, do: 1, else: -1),
        opponents: [opponent | player.opponents],
        floats: [way | player.floats]
    }
  end

  defp points(code) when code in ["1", "+", "U"], do: 2
  defp points(code) when code in ["=", "H"], do: 1
  defp points(_code), do: 0

  @doc "The colour a player is due (C.04.3, 1.7), or nil before the first game."
  def due(%{colours: []}), do: nil

  def due(%{difference: difference, colours: colours}) do
    twice = if match?([c, c | _], colours), do: hd(colours)

    cond do
      difference < -1 or twice == :b -> :w
      difference > 1 or twice == :w -> :b
      difference == -1 -> :w
      difference == 1 -> :b
      hd(colours) == :w -> :b
      true -> :w
    end
  end
end

defmodule Teapot.Play do
  @moduledoc "Plays a tournament round by round under one pairing system."

  # Ratings from a bell curve, seeded by rating; the real strength is the rating
  # plus what the rating misses.
  def field(n, rounds, spread, miss, seed) do
    ratings = for i <- 1..n, do: 1900 + spread * Teapot.Luck.normal({seed, :rating, i})

    seeded = ratings |> Enum.sort(:desc) |> Enum.with_index(1)
    strength = Map.new(seeded, fn {r, i} -> {i, r + miss * Teapot.Luck.normal({seed, :miss, i})} end)

    %{
      n: n,
      rounds: rounds,
      strength: strength,
      ratings: Map.new(seeded, fn {r, i} -> {i, r |> round() |> max(1) |> min(3500)} end)
    }
  end

  # `extra` are options for the engine: [] is FIDE Dutch.
  def tournament(extra, field, seed) do
    Enum.reduce_while(1..field.rounds, {:ok, [], []}, fn t, {:ok, history, record} ->
      case pair(extra, field, history) do
        :none ->
          {:halt, {:stuck, t}}

        {pairs, bye} ->
          state = Teapot.Field.state(field.n, history)
          games = if bye, do: %{bye => {nil, nil, "U"}}, else: %{}

          games =
            Enum.reduce(pairs, games, fn {w, b}, games ->
              {for_white, for_black} = result(field, seed, t, w, b)
              Map.merge(games, %{w => {b, :w, for_white}, b => {w, :b, for_black}})
            end)

          {:cont, {:ok, history ++ [games], record ++ [{state, pairs, bye}]}}
      end
    end)
  end

  @doc "The position after `history`, as the engine takes it: `{players, options}`."
  def position(field, history) do
    parsed =
      field.n
      |> AinalramiVerify.TrfWriter.write(history, field.rounds, ratings: field.ratings)
      |> Ainalrami.Trf.parse()

    {parsed.players,
     [expected_rounds: field.rounds, initial_colour: parsed.tournament[:initial_colour]]}
  end

  defp pair(extra, field, history) do
    {players, opts} = position(field, history)
    all = Ainalrami.Pairing.pair_next_round(players, extra ++ opts)
    {byes, pairs} = Enum.split_with(all, fn {_, opponent} -> opponent == nil end)
    {pairs, Enum.find_value(byes, fn {player, _} -> player end)}
  rescue
    Ainalrami.Pairing.NoValidPairingError -> :none
  end

  # White is worth 35 points; a draw has chance 0.6 * min(E, 1 - E).
  defp result(field, seed, t, w, b) do
    expected = 1 / (1 + :math.pow(10, (field.strength[b] - field.strength[w] - 35) / 400))
    draw = 0.6 * min(expected, 1 - expected)
    {low, high} = {min(w, b), max(w, b)}
    luck = Teapot.Luck.uniform({seed, :game, t, low, high})
    win = if(low == w, do: expected, else: 1 - expected) - draw / 2

    {for_low, for_high} =
      cond do
        luck < win -> {"1", "0"}
        luck < win + draw -> {"=", "="}
        true -> {"0", "1"}
      end

    if low == w, do: {for_low, for_high}, else: {for_high, for_low}
  end
end
