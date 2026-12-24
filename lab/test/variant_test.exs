defmodule AinalramiLab.VariantTest do
  use ExUnit.Case, async: true

  alias AinalramiLab.Variant

  test "the baseline is the 2026 order, C5 to C21" do
    v = Variant.parse("baseline")
    assert v.order == ~w(C5 C6 C7 C8 C9 C10 C11 C12 C13 C14 C15 C16 C17 C18 C19 C20 C21)
    assert Variant.baseline?(v)
    assert Variant.describe(v) == "the 2026 text"
  end

  test "drop, move, swap" do
    assert Variant.parse("drop:C12,c13").order -- ~w(C5 C6 C7 C8 C9 C10 C11) ==
             ~w(C14 C15 C16 C17 C18 C19 C20 C21)

    moved = Variant.parse("move:C14:before:C10").order
    assert Enum.take(moved, 6) == ~w(C5 C6 C7 C8 C9 C14)
    assert Enum.at(Variant.parse("move:C5:after:C21").order, -1) == "C5"
    swapped = Variant.parse("swap:C10:C12").order
    assert Enum.at(swapped, 5) == "C12" and Enum.at(swapped, 7) == "C10"
    refute Variant.baseline?(Variant.parse("swap:C10:C12"))
  end

  test "float memory removes or adds the two-rounds-back families" do
    assert Variant.parse("float_memory=1").order ==
             ~w(C5 C6 C7 C8 C9 C10 C11 C12 C13 C14 C15 C18 C19)

    assert Enum.take(Variant.parse("float_memory=3").order, -4) == ~w(C16@3 C17@3 C20@3 C21@3)
    assert Variant.baseline?(Variant.parse("float_memory=2"))
  end

  test "the Teapot system's rules add their criteria after FIDE's" do
    teapot = Variant.parse("float_memory_all=after_c21+colour_memory=both")
    assert teapot.order == Variant.baseline().order ++ ~w(FD FU RC)
    assert Variant.parse("colour_memory=pair").order == Variant.baseline().order
    refute Variant.baseline?(Variant.parse("colour_memory=pair"))
    assert Variant.describe(teapot) =~ "colour_memory=both"
  end

  test "the bar comes after the Teapot system's other rules" do
    all = Variant.parse("bad_luck=on+float_memory_all=after_c21+colour_memory=both+bad_luck=on")
    assert all.order == Variant.baseline().order ++ ~w(FD FU RC BL)
    assert Variant.describe(all) =~ "bad_luck=true"
  end

  test "White for the lower-ranked player changes 5.2.4 and no criterion" do
    v = Variant.parse("c524=lower_white")
    assert v.order == Variant.baseline().order
    refute Variant.baseline?(v)
    assert Variant.baseline?(Variant.parse("c524=higher"))
    assert Variant.describe(v) == "c524=lower_white"
  end

  test "the opposition comes last of all" do
    v = Variant.parse("opposition=on+bad_luck=on+opposition=on")
    assert v.order == Variant.baseline().order ++ ~w(BL HV OP)
    assert Variant.describe(v) =~ "opposition=true"
  end

  test "a refusal is a game with the other colour than the one due" do
    refusals = &AinalramiLab.Rules.refusals(&1, Variant.baseline())
    assert refusals.([]) == 0
    assert refusals.([:w]) == 0
    assert refusals.([:w, :b, :w, :b]) == 0
    assert refusals.([:w, :w, :b, :b]) == 1
    assert refusals.([:w, :w, :b, :w]) == 2
  end

  test "parameters and readings, combined with +" do
    v =
      Variant.parse(
        "absolute_cd=2+streak=3+c525=tpn+c18=paired+c13=strong_only+c3=off+rematches=allowed"
      )

    assert {v.absolute_cd, v.streak, v.c525, v.c18, v.c13, v.c3, v.rematches} ==
             {2, 3, :tpn, :paired, :strong_only, :off, :allowed}
  end

  test "nonsense is refused by name" do
    for bad <- [
          "drop:C99",
          "frobnicate",
          "streak=1",
          "c525=lottery",
          "move:C5:beside:C6",
          "drop:C12+drop:C12"
        ] do
      assert_raise ArgumentError, fn -> Variant.parse(bad) end
    end
  end
end
