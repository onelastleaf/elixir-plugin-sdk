defmodule Onelastleaf.PluginSDK do
  @moduledoc "Official runtime for trusted onelastleaf process plugins."

  @protocol_schema_sha256 "9b236b37455965858413f5717a88e28568a459e81e87a28ff77be8845bcff75a"
  @maximum_envelope_bytes 64 * 1024 * 1024

  def protocol_schema_sha256, do: @protocol_schema_sha256
  def maximum_envelope_bytes, do: @maximum_envelope_bytes
end
