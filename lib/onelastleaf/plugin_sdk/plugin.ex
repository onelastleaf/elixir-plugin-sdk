defmodule Onelastleaf.PluginSDK.Plugin do
  @moduledoc "A configured plugin and its long-lived oll runtime session."

  alias Onelastleaf.PluginSDK.{Protocol, Runtime}

  @enforce_keys [:id, :version]
  defstruct [:id, :version, actions: %{}]

  @type handler ::
          (Onelastleaf.PluginSDK.ActionContext.t(), [String.t()] ->
             Onelastleaf.PluginSDK.ActionResult.t())
  @type t :: %__MODULE__{
          id: String.t(),
          version: String.t(),
          actions: %{String.t() => {String.t(), handler()}}
        }

  def new!(id, version) when is_binary(id) and is_binary(version) do
    unless Protocol.valid_plugin_id?(id), do: raise(ArgumentError, "invalid plugin ID")

    if version == "" or not String.valid?(version),
      do: raise(ArgumentError, "plugin version must be nonempty UTF-8")

    %__MODULE__{id: id, version: version}
  end

  def action(%__MODULE__{} = plugin, name, description, handler)
      when is_binary(name) and is_binary(description) and is_function(handler, 2) do
    if name == "" or not String.valid?(name) or Map.has_key?(plugin.actions, name) do
      raise ArgumentError, "action names must be nonempty, valid UTF-8, and unique"
    end

    unless String.valid?(description),
      do: raise(ArgumentError, "action descriptions must be valid UTF-8")

    %{plugin | actions: Map.put(plugin.actions, name, {description, handler})}
  end

  def run!(%__MODULE__{} = plugin), do: Runtime.run!(plugin)
end
