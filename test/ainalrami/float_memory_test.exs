defmodule Ainalrami.FloatMemoryTest do
  @moduledoc """
  `:float_memory`, the Teapot system's own rule: floats of the whole tournament
  count, not only those of the last two rounds. FIDE Dutch without it.
  """
  use ExUnit.Case, async: true

  alias Ainalrami.{Pairing, Trf}

  # Round 5 of 6. On 2.0 are 1, 5, 7 and 9, and one of them has to go down to 8.
  # Player 1 has not floated yet. Player 5 went down in round 2 and up in
  # rounds 3 and 4; round 2 is three rounds ago, so C14 and C16 no longer see it.
  @round5 """
  012 float memory
  062 10
  092 Individual: Swiss-System
  XXR 6
  152 W
  001    1      P1                                2590                             2.0    1     6 w 1     2 b =     4 w 0     7 b =
  001    2      P2                                2580                             2.5    2     7 b 1     1 w =     5 b 0    10 w 1
  001    3      P3                                2570                             3.0    3     8 w 1     4 b 0    10 w 1     9 b 1
  001    4      P4                                2560                             3.5    4     9 b =     3 w 1     1 b 1     5 w 1
  001    5      P5                                2550                             2.0    5    10 w =     6 b =     2 w 1     4 b 0
  001    6      P6                                2540                             1.0    6     1 b 0     5 w =     7 b 0     8 w =
  001    7      P7                                2530                             2.0    7     2 w 0     8 b =     6 w 1     1 w =
  001    8      P8                                2520                             1.0    8     3 b 0     7 w =     9 b 0     6 b =
  001    9      P9                                2510                             2.0    9     4 w =    10 b =     8 w 1     3 w 0
  001   10      P10                               2500                             1.0   10     5 b =     9 w =     3 b 0     2 b 0
  """

  @places [:before_c14, :after_c17, :after_c21]

  defp players, do: Trf.parse(@round5).players
  defp opts(more \\ []), do: [expected_rounds: 6, initial_colour: "w"] ++ more

  defp opponent(pairs, x),
    do:
      Enum.find_value(pairs, fn
        {^x, o} -> o
        {o, ^x} -> o
        _ -> nil
      end)

  test "FIDE Dutch sends the player down who floated three rounds ago" do
    assert players() |> Pairing.pair_next_round(opts()) |> opponent(8) == 5
  end

  test "with the rule the player who never floated goes, wherever the rule stands" do
    for place <- @places do
      pairs = Pairing.pair_next_round(players(), opts(float_memory: place))
      assert opponent(pairs, 8) == 1, "#{place}: #{inspect(pairs)}"
    end
  end

  test "off is FIDE Dutch" do
    assert Pairing.pair_next_round(players(), opts(float_memory: nil)) ==
             Pairing.pair_next_round(players(), opts())
  end

  test "the report names the rule only when it is in force" do
    labels = fn opts ->
      pairs = Pairing.pair_next_round(players(), opts)

      for bracket <- Pairing.explain_round(players(), pairs, opts),
          {label, _} <- bracket.rungs,
          uniq: true,
          do: label
    end

    assert "FD downfloats so far" in labels.(opts(float_memory: :after_c17))
    refute "FD downfloats so far" in labels.(opts())
  end

  test "pair_variants/3 pairs with the rule too" do
    opts = opts(float_memory: :after_c17)
    assert [{:ok, pairs}] = Pairing.pair_variants(players(), [%{}], opts)
    assert pairs == Pairing.pair_next_round(players(), opts)
  end

  test "any other place is refused" do
    assert_raise ArgumentError, ~r/float_memory/, fn ->
      Pairing.pair_next_round(players(), opts(float_memory: :first))
    end
  end
end
