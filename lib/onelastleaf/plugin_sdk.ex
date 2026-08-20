defmodule Onelastleaf.PluginSDK do
  @moduledoc "Official runtime for trusted onelastleaf process plugins."

  @maximum_envelope_bytes 64 * 1024 * 1024

  def maximum_envelope_bytes, do: @maximum_envelope_bytes
end
