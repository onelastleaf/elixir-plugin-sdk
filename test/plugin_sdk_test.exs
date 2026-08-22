defmodule Onelastleaf.PluginSDKTest do
  use ExUnit.Case, async: true

  alias Onelastleaf.PluginSDK.{ActionResult, Plugin}

  test "declares Elixir 1.16 as the minimum supported release" do
    assert Mix.Project.config()[:elixir] == "~> 1.16"
  end

  test "uses the final Hex package identity and GPL-or-later metadata" do
    config = Mix.Project.config()

    assert config[:version] == "0.1.0"
    assert config[:name] == "onelastleaf_plugin_sdk"
    assert config[:package][:name] == "onelastleaf_plugin_sdk"
    assert config[:package][:licenses] == ["GPL-3.0-or-later"]
    assert "CHANGELOG.md" in config[:package][:files]
    assert config[:docs][:source_ref] == "v0.1.0"
    assert "CHANGELOG.md" in config[:docs][:extras]

    license = File.read!("LICENSE")
    assert license =~ "onelastleaf_plugin_sdk - official onelastleaf plugin SDK for Elixir"
    refute license =~ "nvim-config"
  end

  test "keeps internal fixtures out of unit test discovery" do
    [ignore_fixture] = Mix.Project.config()[:test_ignore_filters]

    assert ignore_fixture.("test/fixtures/conformance.exs")
    refute ignore_fixture.("test/session_test.exs")
  end

  test "rejects plugin metadata that cannot cross protobuf string fields" do
    assert_raise ArgumentError, ~r/version must be nonempty UTF-8/, fn ->
      Plugin.new!("example.invalid", <<255>>)
    end

    plugin = Plugin.new!("example.valid", "0.1.0")
    handler = fn _context, _arguments -> ActionResult.string("ok") end

    assert_raise ArgumentError, ~r/action names must be/, fn ->
      Plugin.action(plugin, <<255>>, "description", handler)
    end

    assert_raise ArgumentError, ~r/descriptions must be valid UTF-8/, fn ->
      Plugin.action(plugin, "action", <<255>>, handler)
    end
  end
end
