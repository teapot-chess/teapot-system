defmodule Teapot.SourceTest do
  use ExUnit.Case, async: true

  test "lib/teapot is the engine of this repository, renamed" do
    for {path, content} <- Teapot.Source.files() do
      assert File.read!(Path.join("lib", path)) == content,
             "lib/#{path} is behind: run `elixir sync.exs write` in this folder"
    end
  end

  test "nothing in it goes back to the plain engine" do
    for {path, content} <- Teapot.Source.files() do
      refute content =~ ~r/alias Ainalrami\.\{/, path

      refute content =~
               ~r/Ainalrami\.(Pairing|ByePreference|OptimalMatchings|CardinalityMatching|WeightedMatching)\b/,
             path
    end
  end
end
