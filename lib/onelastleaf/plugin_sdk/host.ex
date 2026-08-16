defmodule Onelastleaf.PluginSDK.Host do
  @moduledoc "Host calls available to action code."
  defstruct [:owner, :sender, :maximum_artifact_chunk_bytes, :maximum_call_depth]

  def call(%__MODULE__{} = host, call, %Oll.Protocol.TraceContext{} = trace) do
    request = %Oll.Protocol.HostCallRequest{call: call}

    case request(host, {:host_call, request}, trace) do
      {:host_result, %{result: {:error, error}}} ->
        {:error, {:host, error}}

      {:host_result, response} ->
        {:ok, response}

      {:protocol_error, error} ->
        {:error, {:host, error}}

      _ ->
        {:error, :unexpected_host_response}
    end
  end

  def get_config(host, path, trace) do
    with {:ok, %{result: {:get_config, response}}} <-
           call(host, {:get_config, %Oll.Protocol.GetConfigRequest{path: path}}, trace) do
      {:ok, response}
    end
  end

  def invoke_config_function(host, function, arguments, trace) do
    request = %Oll.Protocol.InvokeConfigFunctionRequest{
      function: function,
      arguments: arguments
    }

    with {:ok, %{result: {:invoke_config_function, response}}} <-
           call(host, {:invoke_config_function, request}, trace) do
      {:ok, response}
    end
  end

  def log(host, level, target, message, fields, trace) do
    now = System.system_time(:nanosecond)

    record = %Oll.Protocol.LogRecord{
      timestamp: %Google.Protobuf.Timestamp{
        seconds: div(now, 1_000_000_000),
        nanos: rem(now, 1_000_000_000)
      },
      level: level,
      target: target,
      message: message,
      fields: fields
    }

    case Onelastleaf.PluginSDK.Sender.send(host.sender, {:log, record}, trace) do
      {:ok, _} -> :ok
      error -> error
    end
  end

  def store_artifact(host, job_id, artifact, chunks, trace) do
    chunks = Enum.to_list(chunks)
    validate_artifact!(host, artifact, chunks)

    start = %Oll.Protocol.ArtifactTransferStart{
      job_id: %Oll.Protocol.PluginJobId{value: job_id},
      artifact: artifact,
      chunk_count: length(chunks)
    }

    case request(host, {:artifact_start, start}, trace) do
      {:artifact_accepted, %{artifact_id: artifact_id}}
      when artifact_id == artifact.artifact_id ->
        :ok

      _ ->
        raise "host did not accept the artifact transfer"
    end

    chunks
    |> Enum.with_index()
    |> Enum.each(fn {data, chunk_index} ->
      chunk = %Oll.Protocol.ArtifactTransferChunk{
        artifact_id: artifact.artifact_id,
        chunk_index: chunk_index,
        data: data
      }

      {:ok, _} = Onelastleaf.PluginSDK.Sender.send(host.sender, {:artifact_chunk, chunk}, trace)
    end)

    complete = %Oll.Protocol.ArtifactTransferComplete{artifact_id: artifact.artifact_id}

    case request(host, {:artifact_complete, complete}, trace) do
      {:artifact_stored, %{artifact_id: artifact_id} = stored}
      when artifact_id == artifact.artifact_id ->
        {:ok, stored}

      _ ->
        raise "host did not acknowledge the stored artifact"
    end
  end

  defp request(host, payload, trace) do
    case Onelastleaf.PluginSDK.Sender.send_request(
           host.sender,
           payload,
           trace,
           host.owner
         ) do
      {:ok, message_id} ->
        receive do
          {:oll_host_response, ^message_id, response} -> response
        end

      {:error, reason} ->
        raise "could not send host request: #{inspect(reason)}"
    end
  end

  defp validate_artifact!(host, artifact, chunks) do
    if is_nil(artifact) or is_nil(artifact.artifact_id) or
         not Regex.match?(
           ~r/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/,
           artifact.artifact_id.value
         ) or
         artifact.file_name == "" or artifact.media_type == "" or byte_size(artifact.sha256) != 32 do
      raise ArgumentError, "artifact descriptor is invalid"
    end

    if chunks == [] or Enum.any?(chunks, &(not is_binary(&1) or &1 == "")) do
      raise ArgumentError, "artifact chunks must be nonempty binaries"
    end

    if Enum.any?(chunks, &(byte_size(&1) > host.maximum_artifact_chunk_bytes)) do
      raise ArgumentError, "artifact chunk exceeds the negotiated limit"
    end

    size = Enum.reduce(chunks, 0, &(byte_size(&1) + &2))
    hash = Enum.reduce(chunks, :crypto.hash_init(:sha256), &:crypto.hash_update(&2, &1))

    if artifact.size_bytes != size or artifact.sha256 != :crypto.hash_final(hash) do
      raise ArgumentError, "artifact size or SHA-256 does not match its bytes"
    end
  end
end
