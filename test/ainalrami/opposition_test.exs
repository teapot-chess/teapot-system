defmodule Ainalrami.OppositionTest do
  @moduledoc """
  The Teapot system's fifth rule (`opposition: true`), after all other criteria:
  the upper half of a score group meets the lower half, and in there whoever has
  met strong opponents gets a weak one.
  """
  use ExUnit.Case, async: true

  alias Ainalrami.{Pairing, Trf}

  # Round 2 of 5. White won everywhere, so the winners 1, 3, 6 and 8 are all due
  # Black and the losers 2, 4, 5 and 7 all White: colours leave every choice open.
  # Player 1 has met number 5 and player 3 only number 7; player 6 has met number 2
  # and player 8 only number 4.
  @white_wins """
  012 opposition
  062 8
  092 Individual: Swiss-System
  XXR 5
  152 W
  001    1      P1                                2400                             1.0    1     5 w 1
  001    2      P2                                2300                             0.0    2     6 b 0
  001    3      P3                                2200                             1.0    3     7 w 1
  001    4      P4                                2100                             0.0    4     8 b 0
  001    5      P5                                2000                             0.0    5     1 b 0
  001    6      P6                                1900                             1.0    6     2 w 1
  001    7      P7                                1800                             0.0    7     3 b 0
  001    8      P8                                1700                             1.0    8     4 w 1
  """

  @rule [opposition: true]
  @teapot [float_memory: :after_c21, colour_memory: :both, bad_luck: true] ++
            [colour_tie: :lower_white, opposition: true]

  defp read(trf) do
    %{players: players, tournament: tournament} = Trf.parse(trf)
    {players, [expected_rounds: tournament.number_of_rounds, initial_colour: "w"]}
  end

  defp meet({players, opts}, more) do
    players
    |> Pairing.pair_next_round(opts ++ more)
    |> Enum.map(fn {a, b} -> Enum.sort([a, b]) end)
    |> Enum.sort()
  end

  defp rated({players, opts}, ratings),
    do: {Enum.map(players, &%{&1 | fide_rating: Map.get(ratings, &1.rank, &1.fide_rating)}), opts}

  test "strong opponents so far, a weak one now" do
    assert meet(read(@white_wins), []) == [[1, 6], [2, 5], [3, 8], [4, 7]]
    assert meet(read(@white_wins), @rule) == [[1, 8], [2, 7], [3, 6], [4, 5]]
    assert meet(read(@white_wins), @teapot) == [[1, 8], [2, 7], [3, 6], [4, 5]]
  end

  test "it is the ratings that decide, not the numbers" do
    # Player 1's opponent was the weakest of all, player 3's the strongest.
    round = rated(read(@white_wins), %{5 => 1200, 7 => 2700, 2 => 2000, 4 => 2000})
    assert [1, 6] in meet(round, @rule) and [3, 8] in meet(round, @rule)
  end

  test "the upper half still meets the lower half" do
    # 1 and 3 are the upper winners, 2 and 4 the upper losers, whatever the ratings.
    for shift <- 1..40 do
      ratings = Map.new(1..8, &{&1, 1000 + rem(&1 * &1 * 37 * shift, 1500)})

      for [a, b] <- meet(rated(read(@white_wins), ratings), @rule) do
        assert a in 1..4 and b in 5..8, "#{a} meets #{b} with #{inspect(ratings)}"
      end
    end
  end

  test "nobody rated: FIDE's order" do
    round = {players, opts} = rated(read(@white_wins), Map.new(1..8, &{&1, 0}))
    assert meet(round, @rule) == meet(round, [])

    without = {Enum.map(players, &Map.delete(&1, :fide_rating)), opts}
    assert meet(without, @rule) == meet(round, [])
  end

  test "a player without a rating counts as average" do
    # The average of the others is 2042.86, rounded to 2043.
    average = rated(read(@white_wins), %{2 => 2043})
    assert meet(rated(read(@white_wins), %{2 => 0}), @rule) == meet(average, @rule)
  end

  test "round 1 is FIDE's, the bye too" do
    for n <- 5..12 do
      players =
        for rank <- 1..n,
            do: %{rank: rank, points: 0.0, games: [], fide_rating: 2500 - rank * rank}

      opts = [expected_rounds: 5, initial_colour: "w"]
      fide = Enum.sort(Pairing.pair_next_round(players, opts))
      assert Enum.sort(Pairing.pair_next_round(players, opts ++ @rule)) == fide
      assert Enum.sort(Pairing.pair_later_round(players, opts ++ @rule)) == fide
    end
  end

  test "off is off" do
    for value <- [false, nil] do
      assert meet(read(@white_wins), opposition: value) == meet(read(@white_wins), [])
    end
  end

  test "the report names its two criteria last, and only when it is in force" do
    {players, opts} = read(@white_wins)

    labels = fn more ->
      pairs = Pairing.pair_next_round(players, opts ++ more)
      [bracket | _] = Pairing.explain_round(players, pairs, opts ++ more)
      Enum.map(bracket.rungs, &elem(&1, 0))
    end

    assert Enum.take(labels.(@teapot), -3) ==
             ["BL bad luck so far", "HV upper half against lower", "OP opposition so far"]

    refute "OP opposition so far" in labels.([])
  end

  test "pair_variants/3 pairs with it too" do
    {players, opts} = read(@white_wins)
    assert [{:ok, pairs}] = Pairing.pair_variants(players, [%{}], opts ++ @rule)
    assert Enum.sort(pairs) == Enum.sort(Pairing.pair_next_round(players, opts ++ @rule))
  end

  test "anything else is refused" do
    assert_raise ArgumentError, ~r/opposition/, fn -> meet(read(@white_wins), opposition: :on) end
  end
end
