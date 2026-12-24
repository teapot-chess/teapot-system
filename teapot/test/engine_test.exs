# The tests of the engine and of the five rules, from ../test/ainalrami, asked of
# the package instead. So they run on the published Ainalrami, not on the copy in
# this repository.
compile = fn path ->
  path = Path.join(Teapot.Source.root(), path)
  path |> File.read!() |> Teapot.Source.rename() |> Code.compile_string(path)
end

compile.("test/support/fuzz_tournament.ex")

for name <- ~w(float_memory colour_memory bad_luck lower_white opposition pairing
      bye_preferences direct_bracket optimal_matchings cardinality_matching
      weighted_matching weighted_matching_ops) do
  compile.("test/ainalrami/#{name}_test.exs")
end
