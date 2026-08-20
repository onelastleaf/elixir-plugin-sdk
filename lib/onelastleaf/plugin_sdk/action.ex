defmodule Onelastleaf.PluginSDK.ActionResult do
  @moduledoc "A successful terminal action result."
  defstruct value: nil, artifacts: []

  @type t :: %__MODULE__{
          value: Oll.Protocol.ConfigValue.t() | nil,
          artifacts: [Oll.Protocol.ArtifactDescriptor.t()]
        }

  def string(value) when is_binary(value) do
    %__MODULE__{value: %Oll.Protocol.ConfigValue{kind: {:string_value, value}}}
  end

  def boolean(value) when is_boolean(value) do
    %__MODULE__{value: %Oll.Protocol.ConfigValue{kind: {:bool_value, value}}}
  end

  def integer(value) when is_integer(value) do
    %__MODULE__{value: %Oll.Protocol.ConfigValue{kind: {:integer_value, value}}}
  end

  def with_artifacts(%__MODULE__{} = result, artifacts) when is_list(artifacts) do
    %{result | artifacts: artifacts}
  end
end

defmodule Onelastleaf.PluginSDK.ActionContext do
  @moduledoc "Per-job host capabilities and cancellation state."
  @enforce_keys [:job_id, :trace, :cancellation, :host, :parent_call_id]
  defstruct [
    :job_id,
    :deadline,
    :trace,
    :cancellation,
    :host,
    :parent_call_id,
    :artifact_registry
  ]

  @type t :: %__MODULE__{
          job_id: String.t(),
          deadline: Google.Protobuf.Timestamp.t() | nil,
          trace: Oll.Protocol.TraceContext.t(),
          cancellation: Onelastleaf.PluginSDK.Cancellation.t(),
          host: Onelastleaf.PluginSDK.Host.t(),
          parent_call_id: non_neg_integer(),
          artifact_registry: :ets.tid() | nil
        }

  @doc false
  def initialize_job_state(%__MODULE__{} = context) do
    # The action process owns this unnamed table, so the VM deletes it even if
    # forced cancellation kills the job. Public access lets child Tasks spawned
    # by the trusted action record successful transfers in the same registry.
    registry =
      :ets.new(__MODULE__, [
        :set,
        :public,
        read_concurrency: true,
        write_concurrency: true
      ])

    %{context | artifact_registry: registry}
  end

  def cancelled?(%__MODULE__{cancellation: cancellation}) do
    Onelastleaf.PluginSDK.Cancellation.cancelled?(cancellation)
  end

  def check_cancellation!(%__MODULE__{cancellation: cancellation}) do
    Onelastleaf.PluginSDK.Cancellation.check!(cancellation)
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
    case Onelastleaf.PluginSDK.ArtifactTransfer.store(
           context.host,
           context.job_id,
           artifact,
           chunks,
           context.trace
         ) do
      {:ok, _stored} = result ->
        record_stored_artifact(context, artifact)
        result

      error ->
        error
    end
  end

  @doc false
  def validate_result!(%__MODULE__{} = context, %Onelastleaf.PluginSDK.ActionResult{} = result) do
    validate_result_value!(result.value)

    ids =
      Enum.map(result.artifacts, fn
        %Oll.Protocol.ArtifactDescriptor{
          artifact_id: %Oll.Protocol.PluginArtifactId{value: artifact_id}
        } = artifact ->
          unless :ets.lookup(context.artifact_registry, artifact_id) == [
                   {artifact_id, artifact}
                 ] do
            raise ArgumentError,
                  "action result contains an artifact that oll did not acknowledge as stored"
          end

          artifact_id

        _other ->
          raise ArgumentError, "action result contains an invalid artifact descriptor"
      end)

    if length(ids) != MapSet.size(MapSet.new(ids)) do
      raise ArgumentError, "action result contains duplicate artifacts"
    end

    :ok
  end

  defp nested_trace!(context) do
    depth = context.trace.call_depth + 1

    if depth > context.host.maximum_call_depth do
      raise "host call exceeds the negotiated call-depth limit"
    end

    %{context.trace | parent_call_id: context.parent_call_id, call_depth: depth}
  end

  defp record_stored_artifact(
         context,
         %Oll.Protocol.ArtifactDescriptor{
           artifact_id: %Oll.Protocol.PluginArtifactId{value: artifact_id}
         } = artifact
       ) do
    true = :ets.insert(context.artifact_registry, {artifact_id, artifact})
    :ok
  end

  defp validate_result_value!(nil), do: :ok

  defp validate_result_value!(%Oll.Protocol.ConfigValue{} = value) do
    case Onelastleaf.PluginSDK.Protocol.validate_serializable_config_value(value) do
      :ok -> :ok
      {:error, reason} -> raise ArgumentError, "action result value is invalid: #{reason}"
    end
  end

  defp validate_result_value!(_value) do
    raise ArgumentError, "action result value must be a ConfigValue or nil"
  end
end
