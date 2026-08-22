defmodule Onelastleaf.PluginSDK.ActionResult do
  @moduledoc """
  A successful terminal action result.

  Return a value created by `string/1`, `boolean/1`, or `integer/1` from an
  action handler. Use `with_artifacts/2` to include artifacts that the same
  action has already stored through `Onelastleaf.PluginSDK.ActionContext.store_artifact/3`.
  """
  defstruct value: nil, artifacts: []

  @opaque t :: %__MODULE__{
            value: Oll.Protocol.ConfigValue.t() | nil,
            artifacts: [Oll.Protocol.ArtifactDescriptor.t()]
          }

  @doc "Creates a string result."
  @spec string(String.t()) :: t()
  def string(value) when is_binary(value) do
    %__MODULE__{value: %Oll.Protocol.ConfigValue{kind: {:string_value, value}}}
  end

  @doc "Creates a boolean result."
  @spec boolean(boolean()) :: t()
  def boolean(value) when is_boolean(value) do
    %__MODULE__{value: %Oll.Protocol.ConfigValue{kind: {:bool_value, value}}}
  end

  @doc "Creates an integer result."
  @spec integer(integer()) :: t()
  def integer(value) when is_integer(value) do
    %__MODULE__{value: %Oll.Protocol.ConfigValue{kind: {:integer_value, value}}}
  end

  @doc """
  Adds stored artifacts to a result.

  Every descriptor must exactly match an artifact previously acknowledged by
  oll during the current action. Duplicate descriptors are rejected when the
  handler returns.
  """
  @spec with_artifacts(t(), [Oll.Protocol.ArtifactDescriptor.t()]) :: t()
  def with_artifacts(%__MODULE__{} = result, artifacts) when is_list(artifacts) do
    %{result | artifacts: artifacts}
  end
end

defmodule Onelastleaf.PluginSDK.ActionContext do
  @moduledoc """
  Per-job access to cancellation state and oll host capabilities.

  The SDK supplies a context to every action handler. Do not construct or
  retain it after the handler finishes. Host calls and artifact transfers are
  scoped to the current job and may raise if the job is cancelled or its
  deadline expires.
  """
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

  @opaque t :: %__MODULE__{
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

  @doc "Returns whether oll has requested cancellation of the current job."
  @spec cancelled?(t()) :: boolean()
  def cancelled?(%__MODULE__{cancellation: cancellation}) do
    Onelastleaf.PluginSDK.Cancellation.cancelled?(cancellation)
  end

  @doc "Raises if oll has requested cancellation of the current job."
  @spec check_cancellation!(t()) :: :ok
  def check_cancellation!(%__MODULE__{cancellation: cancellation}) do
    Onelastleaf.PluginSDK.Cancellation.check!(cancellation)
  end

  @doc """
  Reads configuration at `path`.

  Passing `nil` reads the root. On success the returned protobuf response
  contains the requested value.
  """
  @spec get_config(t(), Oll.Protocol.ConfigPath.t() | nil) ::
          {:ok, Oll.Protocol.GetConfigResponse.t()} | {:error, term()}
  def get_config(%__MODULE__{} = context, path \\ nil) do
    Onelastleaf.PluginSDK.Host.get_config(context.host, path, nested_trace!(context))
  end

  @doc """
  Performs a raw oll host call.

  `request` is a `{variant, protobuf_request}` tuple accepted by the
  `Oll.Protocol.HostCallRequest.call` oneof. Prefer a specialized helper when
  one is available.
  """
  @spec host_call(t(), {atom(), struct()}) ::
          {:ok, Oll.Protocol.HostCallResponse.t()} | {:error, term()}
  def host_call(%__MODULE__{} = context, request) do
    Onelastleaf.PluginSDK.Host.call(context.host, request, nested_trace!(context))
  end

  @doc "Invokes a configuration function with protobuf configuration values."
  @spec invoke_config_function(
          t(),
          Oll.Protocol.ConfigFunctionRef.t(),
          [Oll.Protocol.ConfigValue.t()]
        ) :: {:ok, Oll.Protocol.InvokeConfigFunctionResponse.t()} | {:error, term()}
  def invoke_config_function(%__MODULE__{} = context, function, arguments) do
    Onelastleaf.PluginSDK.Host.invoke_config_function(
      context.host,
      function,
      arguments,
      nested_trace!(context)
    )
  end

  @doc """
  Writes a structured log record through oll.

  Field values must be serializable protobuf configuration values. Function
  references are not serializable and are rejected.
  """
  @spec log(t(), Oll.Protocol.LogLevel.t(), String.t(), String.t(), map()) ::
          :ok | {:error, term()}
  def log(%__MODULE__{} = context, level, target, message, fields \\ %{}) do
    Onelastleaf.PluginSDK.Host.log(context.host, level, target, message, fields, context.trace)
  end

  @doc """
  Stores an artifact through oll.

  `chunks` is consumed once and spooled while its size and SHA-256 digest are
  checked against `artifact`. Every chunk must be a nonempty binary no larger
  than the limit negotiated with oll. Include the descriptor in the terminal
  result with `Onelastleaf.PluginSDK.ActionResult.with_artifacts/2` only after
  this function returns successfully.
  """
  @spec store_artifact(t(), Oll.Protocol.ArtifactDescriptor.t(), Enumerable.t()) ::
          {:ok, Oll.Protocol.ArtifactStored.t()}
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
