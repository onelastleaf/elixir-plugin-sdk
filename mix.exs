defmodule OnelastleafPluginSDK.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :onelastleaf_plugin_sdk,
      version: @version,
      elixir: "~> 1.16",
      elixirc_paths: elixirc_paths(Mix.env()),
      test_ignore_filters: [&String.starts_with?(&1, "test/fixtures/")],
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      description: "Official onelastleaf process-plugin SDK for Elixir",
      package: package(),
      source_url: "https://github.com/onelastleaf/elixir-plugin-sdk"
    ]
  end

  def application do
    [extra_applications: [:crypto, :logger]]
  end

  defp deps do
    [
      {:grpc, "~> 1.0.4"},
      {:mint, "~> 1.9"},
      {:protobuf, "~> 0.15"}
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_environment), do: ["lib"]

  defp package do
    [
      licenses: ["GPL-3.0-only"],
      links: %{"GitHub" => "https://github.com/onelastleaf/elixir-plugin-sdk"},
      files: ~w(lib proto mix.exs README.md LICENSE .formatter.exs)
    ]
  end
end
