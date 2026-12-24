defmodule Teapot do
  @moduledoc """
  The Teapot system: FIDE Dutch (C.04.3, 2026) with five rules added. The rules are
  in `docs/teapot-rules.md` of the repository, numbered like C.04.3.

  It is not a FIDE system. A tournament FIDE rates needs the permission of its
  Qualification Commission before it may be paired with it (C.04.2, 1.2).

      players = Ainalrami.Trf.parse(text).players

      Teapot.pair_next_round(players, expected_rounds: 9)
      #=> {:ok, [{12, 3}, {4, 15}, ..., {31, nil}]}

  White comes first in every pair, `nil` is the pairing-allocated bye.

  All five rules are always on. The engine behind it is `Teapot.Pairing`, a copy of
  `Ainalrami.Pairing` in which each rule is an option; without them it pairs FIDE
  Dutch. The two live side by side: this package adds names, it replaces none.

  ## Options

    * `:expected_rounds` - the number of rounds of the tournament. Required: the last
      round has rules of its own.
    * `:initial_colour` - `"w"` or `"b"`, the drawing of lots. Without it, it is read
      off round 1, and is White before round 1.
    * `:point_system` - what a result is worth, as `Ainalrami.Trf` reads it off a file.
    * `:forbidden_pairs` - groups of ranks who must not meet.

  ## What it refuses

  Bye preferences and exclusions, soft pairs and an acceleration change who meets
  whom in ways the rules say nothing about, and nobody has compared them with a
  second implementation. A proof certifies FIDE's rules only. They are refused with
  `{:error, {:unsupported_option, key}}`, not paired as if they had been honoured.

  ## Errors

    * `:no_legal_pairing` - the Chief Arbiter decides;
    * `:expected_rounds_required`, `{:beyond_expected_rounds, round}`;
    * `{:unsupported_option, key}`, `{:invalid_option, key, value}`.

  A list of players that is no list of players raises an `ArgumentError`, as it does
  in Ainalrami.
  """

  alias Ainalrami.Trf
  alias Teapot.Pairing

  @rules [
    float_memory: :after_c21,
    colour_memory: :both,
    bad_luck: true,
    colour_tie: :lower_white,
    opposition: true
  ]

  @options [:expected_rounds, :initial_colour, :point_system, :forbidden_pairs]
  @unsupported [:bye_exclusions, :bye_preferences, :soft_pairs, :proof] ++ Keyword.keys(@rules)

  @doc "The five rules, as options of `Teapot.Pairing`."
  def rules, do: @rules

  @doc "Pairs the next round: `{:ok, pairs}` or `{:error, reason}`. See the moduledoc."
  def pair_next_round(players, opts) do
    with :ok <- check_options(opts) do
      _ = Pairing.check_input!(players, Keyword.take(opts, @options))
      round = Trf.rounds_played(players) + 1

      cond do
        Enum.any?(players, &accelerated?/1) -> {:error, {:unsupported_option, :acceleration}}
        round > opts[:expected_rounds] -> {:error, {:beyond_expected_rounds, round}}
        true -> pair(players, Keyword.take(opts, @options))
      end
    end
  end

  @doc """
  What is on everybody's bar, by rank: `%{floated_down: n, floated_up: n, refused: n,
  total: n}`. It can be read off any tournament, whatever system paired it. Takes
  `:point_system`.
  """
  def bar(players, opts \\ []),
    do: Pairing.bad_luck(players, Keyword.take(opts, [:point_system]))

  defp pair(players, opts) do
    {:ok, Pairing.pair_next_round(players, @rules ++ opts)}
  rescue
    Pairing.NoValidPairingError -> {:error, :no_legal_pairing}
  end

  defp check_options(opts) do
    cond do
      not Keyword.keyword?(opts) ->
        {:error, {:invalid_option, :opts, opts}}

      key = Enum.find(@unsupported, &(opts[&1] not in [nil, [], false])) ->
        {:error, {:unsupported_option, key}}

      opts[:expected_rounds] == nil ->
        {:error, :expected_rounds_required}

      not (is_integer(opts[:expected_rounds]) and opts[:expected_rounds] > 0) ->
        {:error, {:invalid_option, :expected_rounds, opts[:expected_rounds]}}

      true ->
        :ok
    end
  end

  defp accelerated?(%{accelerations: values}) when is_list(values),
    do: Enum.any?(values, &(&1 not in [nil, 0, 0.0]))

  defp accelerated?(_player), do: false
end
