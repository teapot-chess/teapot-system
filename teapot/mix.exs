defmodule Teapot.MixProject do
  use Mix.Project

  # Teapot's own number, not Ainalrami's: see "The version" in README.md.
  @version "0.5.0"
  @source_url "https://github.com/teapot-chess/teapot-system"

  def project do
    [
      app: :teapot,
      version: @version,
      elixir: "~> 1.17",
      start_permanent: Mix.env() == :prod,
      elixirc_paths: if(Mix.env() == :test, do: ["lib", "test/support"], else: ["lib"]),
      deps: deps(),
      name: "Teapot",
      description: "The Teapot system: FIDE Dutch pairings with five rules added.",
      source_url: @source_url
    ]
  end

  def application, do: [extra_applications: [:logger, :crypto]]

  # Ainalrami reads the files, knows what a result is worth and writes the proofs.
  # Nothing in it is changed or replaced: this package only adds modules named
  # `Teapot`. A release tag, never a branch. An application that pins Ainalrami
  # itself says `override: true` there, and its version is the one that runs.
  #
  # With AINALRAMI_PATH set, a checkout on disk instead.
  defp deps do
    case System.get_env("AINALRAMI_PATH") do
      path when is_binary(path) and path != "" ->
        [{:ainalrami, path: path}]

      _ ->
        [{:ainalrami, git: "https://github.com/teapot-chess/Ainalrami.git", tag: "v0.62.0"}]
    end
  end
end
