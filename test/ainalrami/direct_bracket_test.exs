defmodule Ainalrami.DirectBracketTest do
  @moduledoc """
  The direct brackets (`Ainalrami.Pairing`'s "the direct bracket" and "the
  small bracket" sections) answer a bracket without the refinement stages,
  and are claimed to give the stages' own answer wherever they answer at
  all. Two checks of that claim on generated tournaments:

    * `AINALRAMI_DIRECT=check` - every direct answer is held to the stages'
      answer on the same bracket, from the same state, and a difference
      raises;
    * every round is also paired with `AINALRAMI_DIRECT=off`, and the two
      pairings (or refusals) must be the same.

  Certified mode is forced so the field-graph direct brackets run on small
  fields too, and the counters are read to make sure every kind of direct
  answer was actually given - a test that never reached the code under test
  would pass vacuously.
  """

  use ExUnit.Case, async: false

  alias Ainalrami.Pairing
  alias Ainalrami.Test.FuzzTournament, as: Fuzz

  @axes [
    {"plain 4-40", 1..80, 4..40, %{}},
    {"byes and forfeits 4-40", 201..280, 4..40,
     %{
       "PAIRING_FUZZ_BYE_PCT" => "10",
       "PAIRING_FUZZ_FORFEIT_PCT" => "6",
       "PAIRING_FUZZ_WITHDRAW_PCT" => "2"
     }},
    {"forbidden pairs, acceleration, point systems 4-40", 401..480, 4..40,
     %{
       "PAIRING_FUZZ_FORBIDDEN_PCT" => "10",
       "PAIRING_FUZZ_ACCEL" => "mixed",
       "PAIRING_FUZZ_POINT_SYSTEM" => "mixed",
       "PAIRING_FUZZ_INITIAL_COLOUR" => "mixed"
     }},
    {"large 100-180", 601..603, 100..180,
     %{"PAIRING_FUZZ_BYE_PCT" => "3", "PAIRING_FUZZ_FORFEIT_PCT" => "2"}},
    {"large 101-151", 701..702, 101..151,
     %{"PAIRING_FUZZ_BYE_PCT" => "3", "PAIRING_FUZZ_FORFEIT_PCT" => "2"}}
  ]

  setup do
    saved =
      for key <- ~w(AINALRAMI_DIRECT AINALRAMI_CERT AINALRAMI_CERT_STATS),
          do: {key, System.get_env(key)}

    on_exit(fn ->
      Enum.each(saved, fn
        {key, nil} -> System.delete_env(key)
        {key, value} -> System.put_env(key, value)
      end)
    end)

    :ok
  end

  @tag timeout: 600_000
  test "direct answers equal the stages', bracket by bracket and round by round" do
    System.put_env("AINALRAMI_CERT", "force")
    System.put_env("AINALRAMI_CERT_STATS", "1")

    {rounds, stats} =
      Enum.reduce(@axes, {0, %{}}, fn {_label, seeds, range, env}, acc ->
        with_env(env, fn ->
          Enum.reduce(seeds, acc, fn seed, {rounds, stats} ->
            {n, s} = play(seed, range)
            {rounds + n, Map.merge(stats, s, fn _k, a, b -> a + b end)}
          end)
        end)
      end)

    assert rounds > 2_000
    assert Map.get(stats, :direct_ok, 0) > 0, "the walk never answered: #{inspect(stats)}"
    assert Map.get(stats, :direct_small_ok, 0) > 0, "the small bracket never answered"

    # The odd field's shapes, each held to the field path's answer by the
    # check mode: the last bracket (the bye), an odd bracket over the bye
    # group, an even bracket of an odd field; an odd bracket of an even
    # field over the group on zero; and a bracket none of whose members can
    # play each other.
    for kind <- [:last, :odd_bye_group, :even_odd_field, :odd_zero_group, :empty] do
      assert Map.get(stats, {:direct_field_checked, kind}, 0) > 0,
             "no #{kind} bracket was answered directly: #{inspect(stats)}"
    end

    # The odd field's bye bootstrap shown by maximum matchings where the
    # greedy pairing could not, held to the search.
    assert Map.get(stats, :bootstrap_checked, 0) > 0, "no bootstrap was certified by matchings"

    # The slow tail's shapes, each checked where it answers: a bootstrap
    # whose leftover is below the top group (held to the search), the whole
    # compatible graph answering what the sparse oracle missed (its matching
    # checked pair by pair), the small bracket after the walk gave up and an
    # MDP with no partner in its bracket (both held to the stages or the
    # field path).
    for key <- [
          :bootstrap_leftover,
          :oracle_dense,
          :direct_small_fallback,
          :direct_small_stuck_mdp
        ] do
      assert Map.get(stats, key, 0) > 0, "#{key} never answered: #{inspect(stats)}"
    end
  end

  # With rungs of the Teapot system's own the walk gives way to the best matchings
  # (`Ainalrami.Pairing`'s "the best matchings"), and the small bracket reads the
  # longer ladder. Every rule by itself and all of them together.
  @teapot [
    [
      float_memory: :after_c21,
      colour_memory: :both,
      bad_luck: true,
      colour_tie: :lower_white,
      opposition: true
    ],
    [opposition: true],
    [bad_luck: true],
    [float_memory: :before_c14],
    [colour_memory: :opponents]
  ]

  @tag timeout: 600_000
  test "with the Teapot system's rules the best matchings answer as the stages do" do
    System.put_env("AINALRAMI_CERT", "force")
    System.put_env("AINALRAMI_CERT_STATS", "1")

    {rounds, stats} =
      for {_label, seeds, range, env} <- @axes,
          {rules, i} <- Enum.with_index(@teapot),
          reduce: {0, %{}} do
        acc ->
          with_env(env, fn ->
            # All five on a third of the seeds, each by itself on a few others.
            seeds
            |> Enum.filter(&(rem(&1, 12) in if(i == 0, do: [0, 1, 2, 3], else: [3 + i])))
            |> Enum.reduce(acc, fn seed, {rounds, stats} ->
              {n, s} = play(seed, range, rules)
              {rounds + n, Map.merge(stats, s, fn _k, a, b -> a + b end)}
            end)
          end)
      end

    assert rounds > 800

    # Brackets the best matchings answered, some of them with more than one of
    # them left and S1 not wholly against S2; none by the walk.
    assert Map.get(stats, :direct_optimum_ok, 0) > 300
    assert Map.get(stats, :direct_optimum_exchanges, 0) > 0
    assert Map.get(stats, :direct_optimum_held, 0) > 2_000
    assert Map.get(stats, :direct_ok, 0) == 0

    for kind <- [:last, :even, :odd, :odd_bye_group, :even_odd_field, :odd_zero_group, :empty] do
      assert Map.get(stats, {:direct_field_checked, kind}, 0) > 0,
             "no #{kind} bracket was answered directly: #{inspect(stats)}"
    end
  end

  # Real brackets seldom leave the later filters a choice. Graphs with one or two
  # different weights and holes in them do: exchanges between S1 and S2, several ways
  # to make them, several partners afterwards. In every other graph the upper half has
  # few edges to the lower, which takes two exchanges or more.
  test "the filters end on the same matching from the list and from the best matchings" do
    answers =
      for seed <- 1..6_000 do
        draw = fn key, range -> :erlang.phash2({seed, key}, range) end
        apart? = rem(seed, 4) > 1
        nsgb = if apart?, do: 9 + draw.(:size, 4), else: 4 + draw.(:size, 7)
        sgb = if apart?, do: 0, else: max(0, draw.(:mdps, 6) - 2)
        n = nsgb + rem(nsgb, 2)
        share = Enum.at([50, 65, 85], draw.(:share, 3))

        rows =
          for i <- 0..(n - 1) do
            for j <- max(i + 1, sgb)..(n - 1)//1,
                share = if(apart? and i < div(n, 2) and j >= div(n, 2), do: 25, else: share),
                draw.({i, j}, 100) < share do
              {j, if(j == nsgb, do: 1, else: draw.({:weight, i, j}, 1 + rem(seed, 2)))}
            end
          end

        case Pairing.filters_two_ways(rows, sgb, nsgb) do
          nil ->
            :none

          {:aborted, _} ->
            :aborted

          # An MDP that can also be the one floated is left to the filters.
          {_, :aborted} ->
            assert sgb > 0 and rem(nsgb, 2) == 1
            :mdp_may_float

          {stages, choice} ->
            assert choice == stages, "seed #{seed}: #{inspect(rows)}"
            :same
        end
      end

    assert Enum.count(answers, &(&1 == :same)) > 3_000
  end

  # Filter 4.7 has a choice only among exchanges of the same sum, which random graphs
  # do not show. Twelve players (0-5 are S1) and exactly two matchings, both with 4 and
  # 5 leaving S1: one brings in 6 and 9, the other 7 and 8. The first in S2 decides.
  test "of two exchanges with the same sum, the one with the first of S2" do
    edges = [{0, 4}, {1, 5}, {2, 6}, {2, 8}, {3, 9}, {3, 11}, {6, 7}, {7, 10}, {8, 11}, {9, 10}]
    rows = for i <- 0..11, do: for({^i, j} <- edges, do: {j, 0})
    partners = {4, 5, 8, 11, 0, 1, 7, 6, 2, 10, 9, 3}

    assert Pairing.filters_two_ways(rows, 0, 12) == {partners, partners}
  end

  # The pruned walk (`Ainalrami.Pairing`'s "The pruned walk") takes over
  # from a plain walk past its budget; with that budget at nothing, every
  # walk is the pruned one, and each answer is still held to the stages'.
  @tag timeout: 600_000
  test "the pruned walk answers as the stages do" do
    System.put_env("AINALRAMI_CERT", "force")
    System.put_env("AINALRAMI_CERT_STATS", "1")

    {rounds, stats} =
      with_env(%{"AINALRAMI_DIRECT_PLAIN" => "0"}, fn ->
        @axes
        |> Enum.map(fn {label, seeds, range, env} ->
          {label, Enum.take(seeds, 20), range, env}
        end)
        |> Enum.reduce({0, %{}}, fn {_label, seeds, range, env}, acc ->
          with_env(env, fn ->
            Enum.reduce(seeds, acc, fn seed, {rounds, stats} ->
              {n, s} = play(seed, range)
              {rounds + n, Map.merge(stats, s, fn _k, a, b -> a + b end)}
            end)
          end)
        end)
      end)

    assert rounds > 500
    assert Map.get(stats, :direct_pruned_ok, 0) > 0, "the pruned walk never answered"
  end

  defp play(seed, range, rules \\ []) do
    {rounds, player_count, forbidden, roster} = Fuzz.begin!(seed, 9, range)

    {n, _players, stats} =
      Enum.reduce_while(1..rounds, {0, roster, %{}}, fn round, {n, players, stats} ->
        Fuzz.withdraw_some(round, player_count)
        {active, pending} = Fuzz.reveal_late_entrants(players, round)
        active = Fuzz.assign_requested_byes(active)

        opts =
          [
            expected_rounds: rounds,
            forbidden_pairs: forbidden,
            initial_colour: String.downcase(Fuzz.initial_colour()),
            point_system: Fuzz.point_system()
          ] ++ rules

        System.put_env("AINALRAMI_DIRECT", "check")
        checked = pair(active, opts)
        stats = Map.merge(stats, Pairing.take_cert_stats(), fn _k, a, b -> a + b end)
        System.put_env("AINALRAMI_DIRECT", "off")
        reference = pair(active, opts)
        _ = Pairing.take_cert_stats()

        assert checked == reference,
               "seed #{seed} round #{round}: direct #{inspect(checked)} vs stages #{inspect(reference)}"

        case checked do
          {:ok, pairs} ->
            next = Fuzz.apply_round(active, pairs, Fuzz.simulate_results(pairs))
            {:cont, {n + 1, next ++ pending, stats}}

          _ ->
            {:halt, {n + 1, players, stats}}
        end
      end)

    {n, stats}
  end

  defp pair(players, opts) do
    {:ok, Pairing.pair_next_round(players, opts)}
  rescue
    e in Pairing.NoValidPairingError -> {:refused, e.reason}
  end

  defp with_env(env, fun) do
    previous = Map.new(env, fn {k, _} -> {k, System.get_env(k)} end)
    Enum.each(env, fn {k, v} -> System.put_env(k, v) end)

    try do
      fun.()
    after
      Enum.each(previous, fn
        {k, nil} -> System.delete_env(k)
        {k, v} -> System.put_env(k, v)
      end)
    end
  end
end
