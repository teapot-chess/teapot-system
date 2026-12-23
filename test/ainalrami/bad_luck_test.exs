defmodule Ainalrami.BadLuckTest do
  @moduledoc """
  The Teapot system's bar: every float and every refused colour in a game puts one
  on it. `Pairing.bad_luck/2` reads it off; `bad_luck: true` pairs by it, after the
  two rules that look at floats and colours apart.
  """
  use ExUnit.Case, async: true

  alias Ainalrami.{Pairing, Trf}

  # Round 4 of 6. Players 2 and 5 are both due White, equally strongly, and
  # neither was ever refused it. Player 5 has floated once, player 2 never.
  @same_colour """
  012 bad luck
  062 8
  092 Individual: Swiss-System
  XXR 6
  152 W
  001    1      P1                                2590                             2.0    1     5 w 1     4 b 1     2 w 0
  001    2      P2                                2580                             3.0    2     6 b 1     3 w 1     1 b 1
  001    3      P3                                2570                             1.0    3     7 w 1     2 b 0     4 w 0
  001    4      P4                                2560                             2.0    4     8 b 1     1 w 0     3 b 1
  001    5      P5                                2550                             2.0    5     1 b 0     8 w 1     6 b 1
  001    6      P6                                2540                             0.5    6     2 w 0     7 b =     5 w 0
  001    7      P7                                2530                             1.5    7     3 b 0     6 w =     8 b 1
  001    8      P8                                2520                             0.0    8     4 w 0     5 b 0     7 w 0
  """

  # Round 5 of 6. The rules for floats and colours leave a choice of opponents.
  @opponents """
  012 bad luck
  062 8
  092 Individual: Swiss-System
  XXR 6
  152 W
  001    1      P1                                2590                             1.5    1     5 w 0     7 b =     8 w 1     3 b 0
  001    2      P2                                2580                             3.0    2     6 b 1     4 w =     3 b 1     5 w =
  001    3      P3                                2570                             2.0    3     7 w 1     5 b 0     2 w 0     1 w 1
  001    4      P4                                2560                             3.0    4     8 b 1     2 b =     5 w =     6 w 1
  001    5      P5                                2550                             3.0    5     1 b 1     3 w 1     4 b =     2 b =
  001    6      P6                                2540                             2.0    6     2 w 0     8 b 1     7 w 1     4 b 0
  001    7      P7                                2530                             1.5    7     3 b 0     1 w =     6 b 0     8 w 1
  001    8      P8                                2520                             0.0    8     4 w 0     6 w 0     1 b 0     7 b 0
  """

  # Nobody but players 1 and 2 has played round 2: 3 was given the bye, 4 asked for
  # half a point, 5 won by forfeit.
  @byes """
  012 bad luck
  062 6
  092 Individual: Swiss-System
  XXR 5
  152 W
  001    1      P1                                2590                             2.0    1     4 w 1     2 b 1
  001    2      P2                                2580                             0.5    2     5 b =     1 w 0
  001    3      P3                                2570                             1.0    3     6 w 0  0000 - U
  001    4      P4                                2560                             0.5    4     1 b 0  0000 - H
  001    5      P5                                2550                             1.5    5     2 w =     6 - +
  001    6      P6                                2540                             1.0    6     3 b 1     5 - -
  """

  @two [float_memory: :after_c21, colour_memory: :both]
  @three @two ++ [bad_luck: true]

  defp pair(trf, more) do
    %{players: players, tournament: tournament} = Trf.parse(trf)
    Enum.sort(Pairing.pair_next_round(players, opts(tournament, more)))
  end

  defp opts(tournament, more),
    do: [expected_rounds: tournament.number_of_rounds, initial_colour: "w"] ++ more

  defp luck(trf), do: Pairing.bad_luck(Trf.parse(trf).players)
  defp totals(trf), do: Map.new(luck(trf), fn {rank, luck} -> {rank, luck.total} end)

  test "the bar counts floats and refused colours" do
    luck = luck(@opponents)
    assert luck[3] == %{floated_down: 0, floated_up: 2, refused: 1, total: 3}
    assert luck[1] == %{floated_down: 2, floated_up: 0, refused: 0, total: 2}

    assert totals(@opponents) == %{1 => 2, 2 => 1, 3 => 3, 4 => 2, 5 => 2, 6 => 1, 7 => 2, 8 => 3}
  end

  test "a round without a game puts nothing on it" do
    luck = luck(@byes)
    for rank <- 3..6, do: assert(luck[rank].total == 0, "player #{rank}: #{inspect(luck[rank])}")
    assert luck[1] == %{floated_down: 1, floated_up: 0, refused: 0, total: 1}
    assert luck[2] == %{floated_down: 0, floated_up: 1, refused: 0, total: 1}
  end

  test "before the first round everybody's is empty" do
    players = for rank <- 1..4, do: %{rank: rank, points: 0.0, games: []}
    assert Enum.all?(Pairing.bad_luck(players), fn {_, luck} -> luck.total == 0 end)
  end

  test "with as many refusals, the player with more on their bar gets the colour" do
    assert totals(@same_colour)[5] == 1 and totals(@same_colour)[2] == 0
    assert {2, 5} in pair(@same_colour, @two)
    assert {5, 2} in pair(@same_colour, @three)
  end

  test "where floats and colours leave a choice, the lower bars are hit" do
    assert pair(@opponents, @two) == [{1, 2}, {5, 6}, {7, 4}, {8, 3}]
    assert pair(@opponents, @three) == [{1, 4}, {2, 7}, {5, 6}, {8, 3}]
  end

  test "off is off" do
    for trf <- [@same_colour, @opponents, @byes], more <- [[], @two] do
      assert pair(trf, more ++ [bad_luck: false]) == pair(trf, more)
      assert pair(trf, more ++ [bad_luck: nil]) == pair(trf, more)
    end
  end

  test "the report names it last, and only when it is in force" do
    %{players: players, tournament: tournament} = Trf.parse(@opponents)

    labels = fn more ->
      opts = opts(tournament, more)
      pairs = Pairing.pair_next_round(players, opts)
      [bracket | _] = Pairing.explain_round(players, pairs, opts)
      Enum.map(bracket.rungs, &elem(&1, 0))
    end

    assert Enum.take(labels.(@three), -4) ==
             ["FD downfloats so far", "FU upfloats so far", "RC refused colours so far"] ++
               ["BL bad luck so far"]

    refute "BL bad luck so far" in labels.(@two)
  end

  test "pair_variants/3 pairs with it too" do
    %{players: players, tournament: tournament} = Trf.parse(@opponents)
    opts = opts(tournament, bad_luck: true)
    assert [{:ok, pairs}] = Pairing.pair_variants(players, [%{}], opts)
    assert pairs == Pairing.pair_next_round(players, opts)
  end

  test "anything else is refused" do
    assert_raise ArgumentError, ~r/bad_luck/, fn -> pair(@opponents, bad_luck: :after_c21) end
  end
end
