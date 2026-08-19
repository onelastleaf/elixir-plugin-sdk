defmodule Onelastleaf.PluginSDKTest do
  use ExUnit.Case, async: true

  alias Onelastleaf.PluginSDK

  test "pins the exact protocol descriptor" do
    assert PluginSDK.protocol_schema_sha256() ==
             "9b236b37455965858413f5717a88e28568a459e81e87a28ff77be8845bcff75a"
  end
end
