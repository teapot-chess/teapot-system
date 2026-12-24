defmodule TeapotTest do
  use ExUnit.Case, async: true

  alias Teapot.Test.Tournament

  defp teapot(players, rounds) do
    {:ok, pairs} = Teapot.pair_next_round(players, expected_rounds: rounds)
    pairs
  end

  defp who(pairs), do: MapSet.new(pairs, fn {a, b} -> MapSet.new([a, b]) end)

  test "without the rules it pairs what Ainalrami pairs, with both loaded" do
    for {n, rounds} <- [{8, 4}, {15, 6}, {30, 7}, {61, 7}, {120, 7}] do
      opts = [expected_rounds: rounds]
      positions = Tournament.positions(n, rounds, n, &Ainalrami.Pairing.pair_next_round(&1, opts))

      for players <- positions do
        assert Teapot.Pairing.pair_next_round(players, opts) ==
                 Ainalrami.Pairing.pair_next_round(players, opts)
      end
    end
  end

  test "it pairs with all five rules, and not what FIDE Dutch pairs" do
    opts = [expected_rounds: 9]
    positions = Tournament.positions(40, 9, 11, &teapot(&1, 9))

    different =
      for players <- positions do
        pairs = teapot(players, 9)
        assert pairs == Teapot.Pairing.pair_next_round(players, Teapot.rules() ++ opts)
        who(pairs) != who(Ainalrami.Pairing.pair_next_round(players, opts))
      end

    # Nobody has a history in round 1; from round 2 on nearly every round differs.
    refute hd(different)
    assert Enum.count(different, & &1) >= 6
  end

  test "forbidden pairs do not meet" do
    [_, players | _] = Tournament.positions(20, 5, 3, &teapot(&1, 5))
    [{a, b} | _] = teapot(players, 5)

    {:ok, pairs} =
      Teapot.pair_next_round(players, expected_rounds: 5, forbidden_pairs: [[a, b]])

    refute MapSet.member?(who(pairs), MapSet.new([a, b]))
    assert length(pairs) == length(teapot(players, 5))
  end

  test "the bar counts floats and refusals" do
    players = 24 |> Tournament.positions(7, 5, &teapot(&1, 7)) |> List.last()
    bar = Teapot.bar(players)

    assert map_size(bar) == 24
    assert Enum.all?(bar, fn {_, b} -> b.total == b.floated_down + b.floated_up + b.refused end)
    assert Enum.any?(bar, fn {_, b} -> b.total > 0 end)
  end

  describe "what it refuses" do
    setup do
      %{players: hd(Tournament.positions(8, 1, 1, &teapot(&1, 5)))}
    end

    test "options the rules say nothing about", %{players: players} do
      for {key, value} <- [
            bye_exclusions: [3],
            bye_preferences: %{3 => :rather_not},
            soft_pairs: [[1, 2]],
            proof: fn _ -> :ok end,
            opposition: true
          ] do
        assert Teapot.pair_next_round(players, [{key, value}, expected_rounds: 5]) ==
                 {:error, {:unsupported_option, key}}
      end

      # Nothing asked for is nothing to refuse.
      assert {:ok, _} = Teapot.pair_next_round(players, expected_rounds: 5, soft_pairs: [])
    end

    test "an acceleration", %{players: players} do
      fast = Enum.map(players, &Map.put(&1, :accelerations, [1.0, 1.0]))
      slow = Enum.map(players, &Map.put(&1, :accelerations, [0.0]))

      assert Teapot.pair_next_round(fast, expected_rounds: 5) ==
               {:error, {:unsupported_option, :acceleration}}

      assert {:ok, _} = Teapot.pair_next_round(slow, expected_rounds: 5)
    end

    test "a tournament without a number of rounds, or past its last", %{players: players} do
      assert Teapot.pair_next_round(players, []) == {:error, :expected_rounds_required}

      assert Teapot.pair_next_round(players, expected_rounds: 0) ==
               {:error, {:invalid_option, :expected_rounds, 0}}

      over = 8 |> Tournament.positions(3, 1, &teapot(&1, 3)) |> List.last()

      assert Teapot.pair_next_round(over, expected_rounds: 2) ==
               {:error, {:beyond_expected_rounds, 3}}
    end

    test "a round nobody can pair" do
      met = [
        %{rank: 1, points: 1.0, games: [%{opponent_rank: 2, colour: "w", result: "1"}]},
        %{rank: 2, points: 0.0, games: [%{opponent_rank: 1, colour: "b", result: "0"}]}
      ]

      assert Teapot.pair_next_round(met, expected_rounds: 3) == {:error, :no_legal_pairing}
    end
  end
end
