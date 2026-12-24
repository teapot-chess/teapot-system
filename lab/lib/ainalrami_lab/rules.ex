defmodule AinalramiLab.Rules do
  @moduledoc """
  The per-pair and per-player articles of C.04.3 (2026), with a variant's
  parameters plugged in. Under `AinalramiLab.Variant.baseline/0` every
  function here answers exactly what `AinalramiVerify.Rules` answers - the
  test suite holds them to that - and the code is kept line for line
  parallel to it so the difference a variant makes is visible.

  The position is `AinalramiVerify.Position`, built from the TRF by the
  verify suite. `position/2` only re-derives the colour preferences
  (1.7.1-1.7.3) when the variant changes what makes one absolute.
  """

  alias AinalramiLab.Variant
  alias AinalramiVerify.Position

  @doc "The position as the variant sees it."
  def position(%Position{} = pos, %Variant{absolute_cd: 1, streak: 2} = v),
    do: pos |> with_refusals(v) |> with_opposition(v)

  def position(%Position{} = pos, %Variant{} = v) do
    players =
      Map.new(pos.players, fn {rank, p} ->
        {rank, %{p | pref: preference(p.cd, p.colours, v)}}
      end)

    %{pos | players: players} |> with_refusals(v) |> with_opposition(v)
  end

  # The Teapot system's fifth rule. `off`: the rating less the average of all rated
  # players, 0 without a rating. `faced`: the sum of that over the opponents met
  # over the board. `upper?`: in the upper half of those in the pool on one score.
  defp with_opposition(pos, %Variant{opposition: false}), do: pos

  defp with_opposition(pos, _v) do
    rated = for {_, %{rating: x}} <- pos.players, x != nil and x > 0, do: x
    count = length(rated)
    # Rounded to the nearest whole number, a half upwards.
    average = if count == 0, do: 0, else: div(2 * Enum.sum(rated) + count, 2 * count)

    off = fn rank ->
      case pos.players[rank].rating do
        x when is_integer(x) and x > 0 -> x - average
        _ -> 0
      end
    end

    upper? = fn rank ->
      same = Enum.filter(pos.pool, &(pos.players[&1].score == pos.players[rank].score))
      2 * (Enum.count(same, &(&1 < rank)) + 1) <= length(same)
    end

    players =
      Map.new(pos.players, fn {rank, p} ->
        faced = p.opponents |> Enum.map(off) |> Enum.sum()
        {rank, Map.merge(p, %{off: off.(rank), faced: faced, upper?: upper?.(rank)})}
      end)

    %{pos | players: players}
  end

  @doc "The Teapot system's HV for one pair: 1 when it stays inside one half of a score group."
  def same_half(pos, a, b) do
    {pa, pb} = {pos.players[a], pos.players[b]}
    if pa.score == pb.score and pa.upper? == pb.upper?, do: 1, else: 0
  end

  @doc "Its OP for one pair: each player's opposition so far times the other's rating."
  def opposition(pos, a, b) do
    {pa, pb} = {pos.players[a], pos.players[b]}
    pa.faced * pb.off + pb.faced * pa.off
  end

  defp with_refusals(pos, %Variant{colour_memory: nil, bad_luck: false}), do: pos

  defp with_refusals(pos, v) do
    players =
      Map.new(pos.players, fn {rank, p} ->
        refused = refusals(p.colours, v)
        {rank, Map.merge(p, %{refused: refused, bar: refused + floats_played(pos, p)})}
      end)

    %{pos | players: players}
  end

  @doc "The Teapot system's bar: refusals, and floats in games that were played."
  def bar(pos, rank) do
    p = pos.players[rank]
    refusals(p.colours, Variant.baseline()) + floats_played(pos, p)
  end

  defp floats_played(pos, p) do
    games = pos.trf.players[p.rank].games
    Enum.count(p.float, fn {round, _way} -> AinalramiVerify.Trf.played?(games[round].code) end)
  end

  @doc """
  The Teapot system: how many of these games, oldest first, were played with
  the other colour than the one due at the time.
  """
  def refusals(colours, v) do
    {count, _, _} =
      Enum.reduce(colours, {0, 0, []}, fn got, {count, cd, before} ->
        count =
          case preference(cd, before, v) do
            {due, _} when due != got -> count + 1
            _ -> count
          end

        {count, cd + if(got == :w, do: 1, else: -1), before ++ [got]}
      end)

    count
  end

  # 1.7.1-1.7.4, with the thresholds as parameters.
  @doc false
  def preference(_cd, [], _v), do: nil

  def preference(cd, colours, %Variant{absolute_cd: limit, streak: streak}) do
    tail = Enum.take(colours, -streak)

    run =
      case Enum.uniq(tail) do
        [c] when length(tail) == streak -> c
        _ -> nil
      end

    cond do
      cd < -limit -> {:w, :absolute}
      cd > limit -> {:b, :absolute}
      run == :b -> {:w, :absolute}
      run == :w -> {:b, :absolute}
      cd < 0 -> {:w, :strong}
      cd > 0 -> {:b, :strong}
      true -> {Position.opposite(List.last(colours)), :mild}
    end
  end

  @doc """
  [C1] and [C3] under the variant, and the organiser's own pairs who must not meet:
  a player may carry a set of them as `:forbidden`.
  """
  def legal?(pos, a, b, %Variant{} = v) do
    pa = pos.players[a]
    pb = pos.players[b]

    cond do
      a == b -> false
      v.rematches == :forbidden and MapSet.member?(pa.opponents, b) -> false
      match?(%{forbidden: _}, pa) and MapSet.member?(pa.forbidden, b) -> false
      v.c3 == :on and c3_conflict?(pa, pb) -> false
      true -> true
    end
  end

  defp c3_conflict?(pa, pb) do
    match?({c, :absolute} when c != nil, pa.pref) and pa.pref == pb.pref and
      not pa.topscorer? and not pb.topscorer?
  end

  @doc """
  Article 5.2 under the variant: `{white, black, article}`. What
  depends on the variant: the Teapot system's rules, and 5.2.5's number.
  """
  def colours(pos, a, b, %Variant{} = v) do
    pa = pos.players[a]
    pb = pos.players[b]
    {ca, sa} = split(pa.pref)
    {cb, sb} = split(pb.pref)

    {hi, lo} =
      if Position.order_key(pos, a) <= Position.order_key(pos, b), do: {a, b}, else: {b, a}

    cond do
      ca != nil and ca != cb ->
        white_if(a, b, ca, "5.2.1")

      cb != nil and cb != ca ->
        white_if(b, a, cb, "5.2.1")

      ca != nil and sa != sb ->
        if sa > sb, do: white_if(a, b, ca, "5.2.2"), else: white_if(b, a, cb, "5.2.2")

      ca != nil and sa == 3 and abs(pa.cd) != abs(pb.cd) ->
        if abs(pa.cd) > abs(pb.cd),
          do: white_if(a, b, ca, "5.2.2"),
          else: white_if(b, a, cb, "5.2.2")

      v.colour_memory in [:pair, :both] and ca != nil and sa < 3 and pa.refused != pb.refused ->
        {more, less} = if pa.refused > pb.refused, do: {a, b}, else: {b, a}
        white_if(more, less, ca, "Teapot")

      v.bad_luck and ca != nil and sa < 3 and pa.bar != pb.bar ->
        {more, less} = if pa.bar > pb.bar, do: {a, b}, else: {b, a}
        white_if(more, less, ca, "Teapot")

      (alt = alternate(pa.colours, pb.colours)) != nil ->
        if alt == :w, do: {b, a, "5.2.3"}, else: {a, b, "5.2.3"}

      ca != nil and v.c524 == :lower_white ->
        {lo, hi, "Teapot"}

      ca != nil ->
        white_if(hi, lo, ca, "5.2.4")

      true ->
        white_if(hi, lo, c525_colour(pos, hi, v.c525), "5.2.5")
    end
  end

  @doc """
  The Teapot system's RC for one pair, and with `:bar` its BL: how often whoever
  is refused their colour here was refused before, or what is on their bar; 0
  when nobody is.
  """
  def refused_again(pos, a, b, %Variant{} = v, what \\ :refused) do
    {white, black, _} = colours(pos, a, b, v)

    for {x, got} <- [{white, :w}, {black, :b}],
        {due, _} <- [pos.players[x].pref],
        due != got,
        reduce: 0,
        do: (sum -> sum + Map.fetch!(pos.players[x], what))
  end

  @doc "The colour 5.2.5 gives the higher-ranked player `hi` under a reading."
  def c525_colour(pos, hi, reading) do
    case reading do
      :initial ->
        pos.initial_colour

      _ ->
        n = if reading == :tpn, do: hi, else: Map.get(pos.arrival, hi, hi)

        if rem(n, 2) == 1,
          do: pos.initial_colour,
          else: Position.opposite(pos.initial_colour)
    end
  end

  defp white_if(x, y, :w, art), do: {x, y, art}
  defp white_if(x, y, :b, art), do: {y, x, art}

  defp split(nil), do: {nil, 0}
  defp split(pref), do: {elem(pref, 0), Position.strength(pref)}

  defp alternate(ca, cb) do
    Enum.zip(Enum.reverse(ca), Enum.reverse(cb))
    |> Enum.find_value(fn
      {x, y} when x != y -> x
      _ -> nil
    end)
  end

  @doc "[C10]-[C13] for the pair once 5.2 has allocated colours, as `AinalramiVerify.Rules.colour_costs/3`."
  def colour_costs(pos, a, b, %Variant{} = v) do
    {w, bl, _} = colours(pos, a, b, v)
    pw = pos.players[w]
    pb = pos.players[bl]
    top? = pw.topscorer? or pb.topscorer?

    denied = fn p, got -> p.pref != nil and elem(p.pref, 0) != got end
    after_cd = fn p, got -> p.cd + if(got == :w, do: 1, else: -1) end

    three = fn p, got ->
      case Enum.take(p.colours, -2) do
        [^got, ^got] -> true
        _ -> false
      end
    end

    strong? = fn p ->
      case v.c13 do
        :strong_or_absolute -> Position.strength(p.pref) >= 2
        :strong_only -> Position.strength(p.pref) == 2
      end
    end

    list = [{pw, :w}, {pb, :b}]

    %{
      c10: if(top?, do: Enum.count(list, fn {p, g} -> abs(after_cd.(p, g)) > 2 end), else: 0),
      c11: if(top?, do: Enum.count(list, fn {p, g} -> three.(p, g) end), else: 0),
      c12: Enum.count(list, fn {p, g} -> denied.(p, g) end),
      c13: Enum.count(list, fn {p, g} -> denied.(p, g) and strong?.(p) end)
    }
  end

  @doc "Whether `rank` floated `dir` `back` rounds before the round being paired."
  def floated?(pos, rank, dir, back),
    do: Map.get(pos.players[rank].float, pos.round - back) == dir
end
