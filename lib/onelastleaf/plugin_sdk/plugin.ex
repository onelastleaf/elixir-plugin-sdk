defmodule Onelastleaf.PluginSDK.Plugin do
  @moduledoc """
  Defines a plugin and runs its long-lived oll session.

  Build a plugin with `new!/2`, register each action with `action/4`, then pass
  it to `run!/1` from the escript entry point.
  """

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

  @doc """
  Creates a plugin with its permanent ID and implementation version.

  The ID must be a valid dotted plugin ID such as `"example.echo"`. The
  version is reported to oll and must be nonempty UTF-8.
  """
  @spec new!(String.t(), String.t()) :: t()
  def new!(id, version) when is_binary(id) and is_binary(version) do
    unless Protocol.valid_plugin_id?(id), do: raise(ArgumentError, "invalid plugin ID")

    if version == "" or not String.valid?(version),
      do: raise(ArgumentError, "plugin version must be nonempty UTF-8")

    %__MODULE__{id: id, version: version}
  end

  @doc """
  Registers an action handler.

  Action names must be unique, nonempty UTF-8 strings. A handler receives the
  per-job action context and ordered string arguments, and must return an
  `Onelastleaf.PluginSDK.ActionResult`.
  """
  @spec action(t(), String.t(), String.t(), handler()) :: t()
  def action(%__MODULE__{} = plugin, name, description, handler)
      when is_binary(name) and is_binary(description) and is_function(handler, 2) do
    if name == "" or not String.valid?(name) or Map.has_key?(plugin.actions, name) do
      raise ArgumentError, "action names must be nonempty, valid UTF-8, and unique"
    end

    unless String.valid?(description),
      do: raise(ArgumentError, "action descriptions must be valid UTF-8")

    %{plugin | actions: Map.put(plugin.actions, name, {description, handler})}
  end

  @doc """
  Runs the plugin until oll closes the session or the parent-liveness pipe.

  oll supplies the gRPC endpoint in `OLL_PLUGIN_ENDPOINT`. This function
  blocks for the lifetime of the process and raises on setup or protocol
  failures. It returns `:ok` after a graceful oll shutdown.
  """
  @spec run!(t()) :: :ok
  def run!(%__MODULE__{} = plugin), do: Runtime.run!(plugin)
end
