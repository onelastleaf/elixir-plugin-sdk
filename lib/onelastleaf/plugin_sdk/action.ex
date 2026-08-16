defmodule Onelastleaf.PluginSDK.ActionResult do
  @moduledoc "A successful terminal action result."
  defstruct value: nil, artifacts: []

  def string(value) when is_binary(value) do
    %__MODULE__{value: %Oll.Protocol.ConfigValue{kind: {:string_value, value}}}
  end

  def boolean(value) when is_boolean(value) do
    %__MODULE__{value: %Oll.Protocol.ConfigValue{kind: {:bool_value, value}}}
  end

  def integer(value) when is_integer(value) do
    %__MODULE__{value: %Oll.Protocol.ConfigValue{kind: {:integer_value, value}}}
  end
end

defmodule Onelastleaf.PluginSDK.Cancellation do
  @moduledoc "Cooperative cancellation state for one job."

  def cancelled?(reference) do
    case Process.get({__MODULE__, reference}) do
      true -> true
      _ -> receive_cancel(reference)
    end
  end

  def check!(reference) do
    if cancelled?(reference), do: raise(Onelastleaf.PluginSDK.CancelledError)
    :ok
  end

  defp receive_cancel(reference) do
    receive do
      {:oll_cancel, ^reference} ->
        Process.put({__MODULE__, reference}, true)
        true
    after
      0 -> false
    end
  end
end

defmodule Onelastleaf.PluginSDK.CancelledError do
  defexception message: "job was cancelled"
end

defmodule Onelastleaf.PluginSDK.ActionContext do
  @moduledoc "Per-job host capabilities and cancellation state."
  defstruct [:job_id, :deadline, :trace, :cancellation, :host, :parent_call_id]

  def cancelled?(%__MODULE__{cancellation: reference}) do
    Onelastleaf.PluginSDK.Cancellation.cancelled?(reference)
  end

  def check_cancellation!(%__MODULE__{cancellation: reference}) do
    Onelastleaf.PluginSDK.Cancellation.check!(reference)
  end

  def get_config(%__MODULE__{} = context, path \\ nil) do
    Onelastleaf.PluginSDK.Host.get_config(context.host, path, nested_trace!(context))
  end

  def host_call(%__MODULE__{} = context, request) do
    Onelastleaf.PluginSDK.Host.call(context.host, request, nested_trace!(context))
  end

  def invoke_config_function(%__MODULE__{} = context, function, arguments) do
    Onelastleaf.PluginSDK.Host.invoke_config_function(
      context.host,
      function,
      arguments,
      nested_trace!(context)
    )
  end

  def log(%__MODULE__{} = context, level, target, message, fields \\ %{}) do
    Onelastleaf.PluginSDK.Host.log(context.host, level, target, message, fields, context.trace)
  end

  def store_artifact(%__MODULE__{} = context, artifact, chunks) do
    Onelastleaf.PluginSDK.Host.store_artifact(
      context.host,
      context.job_id,
      artifact,
      chunks,
      context.trace
    )
  end

  defp nested_trace!(context) do
    depth = context.trace.call_depth + 1

    if depth > context.host.maximum_call_depth do
      raise "host call exceeds the negotiated call-depth limit"
    end

    %{context.trace | parent_call_id: context.parent_call_id, call_depth: depth}
  end
end
