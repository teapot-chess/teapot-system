defmodule Ainalrami.ColourMemoryTest do
  @moduledoc """
  `:colour_memory`, the Teapot system's second rule: a colour refused in any
  earlier round counts, both for who gets the colour two players are due
  (`:pair`) and for who meets whom (`:opponents`). FIDE Dutch without it.
  """
  use ExUnit.Case, async: true

  alias Ainalrami.{Pairing, Trf}

  # Round 4 of 6. Players 5 and 7 are both due White, equally strongly. Player 7
  # was refused White in round 2, player 5 never was. By 5.2.3 player 5 gets it:
  # in round 3, the last one where their colours differed, 5 had Black.
  @same_colour """
  012 colour memory
  062 8
  092 Individual: Swiss-System
  XXR 6
  152 W
  001    1      P1                                2590                             2.0    1     5 w 1     4 b 0     7 b 1
  001    2      P2                                2580                             2.0    2     6 b 1     7 w 1     4 b 0
  001    3      P3                                2570                             0.5    3     7 w 0     6 b =     5 w 0
  001    4      P4                                2560                             3.0    4     8 b 1     1 w 1     2 w 1
  001    5      P5                                2550                             1.0    5     1 b 0     8 w 0     3 b 1
  001    6      P6                                2540                             1.5    6     2 w 0     3 w =     8 b 1
  001    7      P7                                2530                             1.0    7     3 b 1     2 b 0     1 w 0
  001    8      P8                                2520                             1.0    8     4 w 0     5 b 1     6 w 0
  """

  # Round 4 of 6. Somebody has to be refused White. Dutch makes it player 4, who
  # was refused it in round 2; with other opponents it is player 5, who never was.
  @opponents """
  012 colour memory
  062 8
  092 Individual: Swiss-System
  XXR 6
  152 W
  001    1      P1                                2590                             2.0    1     5 w 0     7 b 1     6 w 1
  001    2      P2                                2580                             2.0    2     6 b 1     4 w 1     3 b 0
  001    3      P3                                2570                             3.0    3     7 w 1     5 b 1     2 w 1
  001    4      P4                                2560                             1.0    4     8 b 1     2 b 0     5 w 0
  001    5      P5                                2550                             2.0    5     1 b 1     3 w 0     4 b 1
  001    6      P6                                2540                             1.0    6     2 w 0     8 b 1     1 b 0
  001    7      P7                                2530                             1.0    7     3 b 0     1 w 0     8 w 1
  001    8      P8                                2520                             0.0    8     4 w 0     6 w 0     7 b 0
  """

  # The last round, 5 of 5. Players 3 and 6 are topscorers and both have an
  # absolute claim to Black. Player 6 was refused twice and player 3 once, but
  # player 3 has just had White twice.
  @last_round """
  012 colour memory
  062 8
  092 Individual: Swiss-System
  XXR 5
  152 W
  001    1      P1                                2590                             3.5    1     5 w 1     6 b 1     8 w =     3 b 1
  001    2      P2                                2580                             1.5    2     6 b 0     5 w 1     3 b 0     4 w =
  001    3      P3                                2570                             2.5    3     7 w 1     8 b =     2 w 1     1 w 0
  001    4      P4                                2560                             1.5    4     8 b 0     7 w 1     5 b 0     2 b =
  001    5      P5                                2550                             2.0    5     1 b 0     2 b 0     4 w 1     7 w 1
  001    6      P6                                2540                             2.5    6     2 w 1     1 w 0     7 b =     8 w 1
  001    7      P7                                2530                             0.5    7     3 b 0     4 b 0     6 w =     5 b 0
  001    8      P8                                2520                             2.0    8     4 w 1     3 w =     1 b =     6 b 0
  """

  @halves [:pair, :opponents, :both]

  defp pair(trf, more \\ []) do
    %{players: players, tournament: tournament} = Trf.parse(trf)
    Enum.sort(Pairing.pair_next_round(players, opts(tournament, more)))
  end

  defp opts(tournament, more),
    do: [expected_rounds: tournament.number_of_rounds, initial_colour: "w"] ++ more

  defp opponents(pairs), do: pairs |> Enum.map(fn {w, b} -> Enum.sort([w, b]) end) |> Enum.sort()

  test "of two players due the same colour, the one refused more often gets it" do
    assert {5, 7} in pair(@same_colour)

    for on <- [:pair, :both] do
      assert {7, 5} in pair(@same_colour, colour_memory: on)
    end

    assert {5, 7} in pair(@same_colour, colour_memory: :opponents)
  end

  test "in the pair only, nobody meets anybody else" do
    for trf <- [@same_colour, @opponents, @last_round] do
      assert opponents(pair(trf, colour_memory: :pair)) == opponents(pair(trf))
    end
  end

  test "the player refused is one who was refused less often" do
    assert pair(@opponents) == [{1, 3}, {2, 7}, {5, 8}, {6, 4}]

    for on <- [:opponents, :both] do
      assert pair(@opponents, colour_memory: on) == [{1, 3}, {2, 8}, {4, 7}, {6, 5}]
    end
  end

  test "two absolute claims stay with FIDE's order: no third White running" do
    assert {6, 3} in pair(@last_round)
    for on <- @halves, do: assert({6, 3} in pair(@last_round, colour_memory: on))
  end

  test "off is FIDE Dutch" do
    for trf <- [@same_colour, @opponents, @last_round] do
      assert pair(trf, colour_memory: nil) == pair(trf)
    end
  end

  test "it goes with the float rule, and the report names both" do
    %{players: players, tournament: tournament} = Trf.parse(@opponents)

    labels = fn more ->
      opts = opts(tournament, more)
      pairs = Pairing.pair_next_round(players, opts)

      for bracket <- Pairing.explain_round(players, pairs, opts),
          {label, _} <- bracket.rungs,
          uniq: true,
          do: label
    end

    both = labels.(float_memory: :after_c21, colour_memory: :both)
    assert "FD downfloats so far" in both
    assert "RC refused colours so far" in both
    refute "RC refused colours so far" in labels.(colour_memory: :pair)
    refute "RC refused colours so far" in labels.([])
  end

  test "pair_variants/3 pairs with the rule too" do
    for trf <- [@same_colour, @opponents], on <- @halves do
      %{players: players, tournament: tournament} = Trf.parse(trf)
      opts = opts(tournament, colour_memory: on)
      assert [{:ok, pairs}] = Pairing.pair_variants(players, [%{}], opts)
      assert pairs == Pairing.pair_next_round(players, opts)
    end
  end

  test "anything else is refused" do
    assert_raise ArgumentError, ~r/colour_memory/, fn ->
      pair(@opponents, colour_memory: true)
    end
  end
end
