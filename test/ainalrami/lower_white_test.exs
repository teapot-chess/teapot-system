defmodule Ainalrami.LowerWhiteTest do
  @moduledoc """
  The Teapot system's fourth rule (`colour_tie: :lower_white`): where FIDE's 5.2.4
  gives the higher ranked player the colour both are due, the lower ranked player
  gets White.
  """
  use ExUnit.Case, async: true

  alias Ainalrami.{Pairing, Trf}

  # Round 2 of 5. Everybody who won had Black, so the winners are all due White
  # and the losers all due Black.
  @black_wins """
  012 lower white
  062 8
  092 Individual: Swiss-System
  XXR 5
  152 W
  001    1      P1                                2590                             0.0    1     5 w 0
  001    2      P2                                2580                             1.0    2     6 b 1
  001    3      P3                                2570                             0.0    3     7 w 0
  001    4      P4                                2560                             1.0    4     8 b 1
  001    5      P5                                2550                             1.0    5     1 b 1
  001    6      P6                                2540                             0.0    6     2 w 0
  001    7      P7                                2530                             1.0    7     3 b 1
  001    8      P8                                2520                             0.0    8     4 w 0
  """

  # Round 2 of 5. Players 6 and 4 are both due White. Player 6 has half a point
  # and player 4 none, so player 6 is the higher ranked (1.2), not player 4.
  @two_scores """
  012 lower white
  062 6
  092 Individual: Swiss-System
  XXR 5
  152 W
  001    1      P1                                2590                             1.0    1     4 w 1
  001    2      P2                                2580                             0.0    2     5 b 0
  001    3      P3                                2570                             0.5    3     6 w =
  001    4      P4                                2560                             0.0    4     1 b 0
  001    5      P5                                2550                             1.0    5     2 w 1
  001    6      P6                                2540                             0.5    6     3 b =
  """

  # Round 5 of 5. Players 5 and 4 are both due White and player 5 is the higher
  # ranked, but their colours differed in round 2, so 5.2.3 decides, not 5.2.4:
  # player 4 had White then.
  @other_colours """
  012 lower white
  062 6
  092 Individual: Swiss-System
  XXR 5
  152 W
  001    1      P1                                2590                             4.0    1     4 w 1     3 b 1     2 b 1     5 w 1
  001    2      P2                                2580                             2.5    2     5 b =     4 b 1     1 w 0     6 b 1
  001    3      P3                                2570                             2.0    3     6 w 1     1 w 0     5 b 0     4 w 1
  001    4      P4                                2560                             1.0    4     1 b 0     2 w 0     6 w 1     3 b 0
  001    5      P5                                2550                             2.0    5     2 w =     6 b =     3 w 1     1 b 0
  001    6      P6                                2540                             0.5    6     3 b 0     5 w =     4 b 0     2 w 0
  """

  @rule [colour_tie: :lower_white]

  defp pair(trf, more) do
    %{players: players, tournament: tournament} = Trf.parse(trf)
    opts = [expected_rounds: tournament.number_of_rounds, initial_colour: "w"] ++ more
    Enum.sort(Pairing.pair_next_round(players, opts))
  end

  defp opponents(pairs), do: pairs |> Enum.map(fn {a, b} -> Enum.sort([a, b]) end) |> Enum.sort()

  test "both due White: the lower ranked player gets it" do
    assert [{2, 5}, {4, 7} | _] =
             Enum.filter(pair(@black_wins, []), fn {w, _} -> w in [2, 4, 5, 7] end)

    assert [{5, 2}, {7, 4}] =
             Enum.filter(pair(@black_wins, @rule), fn {w, _} -> w in [2, 4, 5, 7] end)
  end

  test "both due Black: the lower ranked player still gets White, as with FIDE" do
    losers = fn pairs -> Enum.filter(pairs, fn {w, _} -> w in [1, 3, 6, 8] end) end
    assert losers.(pair(@black_wins, [])) == [{6, 1}, {8, 3}]
    assert losers.(pair(@black_wins, @rule)) == [{6, 1}, {8, 3}]
  end

  test "ranked by score first, then by number" do
    assert {6, 4} in pair(@two_scores, [])
    assert {4, 6} in pair(@two_scores, @rule)
  end

  test "it only speaks when colours do not differ in any earlier round" do
    assert {5, 4} in pair(@other_colours, [])
    assert {5, 4} in pair(@other_colours, @rule)
  end

  test "alone it changes colours, never opponents" do
    for trf <- [@black_wins, @two_scores, @other_colours] do
      assert opponents(pair(trf, @rule)) == opponents(pair(trf, []))
    end
  end

  test "off is off" do
    for trf <- [@black_wins, @two_scores, @other_colours] do
      assert pair(trf, colour_tie: nil) == pair(trf, [])
    end
  end

  test "pair_variants/3 pairs with it too" do
    %{players: players, tournament: tournament} = Trf.parse(@black_wins)
    opts = [expected_rounds: tournament.number_of_rounds, initial_colour: "w"] ++ @rule
    assert [{:ok, pairs}] = Pairing.pair_variants(players, [%{}], opts)
    assert Enum.sort(pairs) == pair(@black_wins, @rule)
  end

  test "anything else is refused" do
    assert_raise ArgumentError, ~r/colour_tie/, fn -> pair(@black_wins, colour_tie: true) end
  end
end
