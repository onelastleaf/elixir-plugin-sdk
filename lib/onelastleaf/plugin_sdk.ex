defmodule Onelastleaf.PluginSDK do
  @moduledoc "Official runtime for trusted onelastleaf process plugins."

  @protocol_schema_sha256 "21c145638fbe6a1f2d9a2cb2114403d4bee4da3c0adbac09e805a98a77d0d4da"
  @maximum_envelope_bytes 64 * 1024 * 1024

  def protocol_schema_sha256, do: @protocol_schema_sha256
  def maximum_envelope_bytes, do: @maximum_envelope_bytes
end
