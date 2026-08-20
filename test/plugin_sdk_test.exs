defmodule Onelastleaf.PluginSDKTest do
  use ExUnit.Case, async: true

  alias Onelastleaf.PluginSDK

  test "publishes the maximum envelope size" do
    assert PluginSDK.maximum_envelope_bytes() == 64 * 1024 * 1024
  end
end
