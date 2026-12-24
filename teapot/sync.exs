# The engine of this package is the one in ../lib/ainalrami, under names of its own.
#
#     cd teapot
#     elixir sync.exs write
#
# writes lib/teapot/ anew. Do it after every change to one of the files below;
# test/source_test.exs fails when it was forgotten.

defmodule Teapot.Source do
  # What differs from Ainalrami, and the one module that calls back into the pairing:
  # left out, a round with bye preferences would be paired by plain FIDE Dutch.
  @modules %{
    "Pairing" => "pairing",
    "ByePreference" => "bye_preference",
    "OptimalMatchings" => "optimal_matchings",
    "CardinalityMatching" => "cardinality_matching",
    "WeightedMatching" => "weighted_matching"
  }

  @names Regex.compile!("Ainalrami\\.(#{@modules |> Map.keys() |> Enum.join("|")})\\b")

  def root, do: Path.expand("..", __DIR__)

  @doc "`[{path in lib/, content}]`: every module above, with what is in its own folder."
  def files do
    engine = Path.join(root(), "lib/ainalrami")

    for {_module, name} <- Enum.sort(@modules),
        path <- [Path.join(engine, name <> ".ex") | Path.wildcard("#{engine}/#{name}/**/*.ex")] do
      relative = Path.relative_to(path, engine)
      {"teapot/#{relative}", header(relative) <> rename(File.read!(path))}
    end
  end

  def rename(source) do
    # `alias Ainalrami.{Pairing, Trf}` becomes a line for each, so that each goes its way.
    lines =
      Regex.replace(~r/alias Ainalrami\.\{([^}]*)\}/, source, fn _, names ->
        names
        |> String.split([",", " ", "\n"], trim: true)
        |> Enum.map_join("\n", &"alias Ainalrami.#{&1}")
      end)

    code = Regex.replace(@names, lines, "Teapot.\\1")
    IO.iodata_to_binary([Code.format_string!(code), "\n"])
  end

  defp header(path) do
    """
    # Written by sync.exs from lib/ainalrami/#{path} of this repository.
    # Change that file, not this one.

    """
  end
end

if System.argv() == ["write"] do
  for {path, content} <- Teapot.Source.files() do
    path = Path.join([__DIR__, "lib", path])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, content)
    IO.puts("wrote #{Path.relative_to(path, __DIR__)}")
  end
end
