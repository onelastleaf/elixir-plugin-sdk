defmodule Onelastleaf.PluginSDK.ArtifactTransfer do
  @moduledoc false

  alias Onelastleaf.PluginSDK.{Cancellation, Host, Protocol, Sender}

  @maximum_chunk_count 4_294_967_295
  @spool_header_bytes 8

  def store(host, job_id, artifact, chunks, trace) do
    validate_descriptor!(artifact)

    with_spool(fn io ->
      transfer = spool_chunks!(io, chunks, host)
      validate_content!(artifact, transfer)
      rewind!(io)
      start_transfer!(host, job_id, artifact, transfer.count, trace)
      send_chunks!(host, artifact, io, transfer.count, trace)
      complete_transfer!(host, artifact, trace)
    end)
  end

  defp start_transfer!(host, job_id, artifact, chunk_count, trace) do
    start = %Oll.Protocol.ArtifactTransferStart{
      job_id: %Oll.Protocol.PluginJobId{value: job_id},
      artifact: artifact,
      chunk_count: chunk_count
    }

    case Host.request(host, {:artifact_start, start}, trace) do
      {:artifact_accepted, %{artifact_id: artifact_id}}
      when artifact_id == artifact.artifact_id ->
        :ok

      _other ->
        raise "host did not accept the artifact transfer"
    end
  end

  defp send_chunks!(host, artifact, io, chunk_count, trace) do
    Enum.each(0..(chunk_count - 1), fn chunk_index ->
      Cancellation.check!(host.cancellation)
      data = read_chunk!(io)

      chunk = %Oll.Protocol.ArtifactTransferChunk{
        artifact_id: artifact.artifact_id,
        chunk_index: chunk_index,
        data: data
      }

      case Sender.send(host.sender, {:artifact_chunk, chunk}, trace, scope: host.cancellation) do
        {:ok, _message_id} -> :ok
        {:error, reason} -> raise "could not send artifact chunk: #{inspect(reason)}"
      end
    end)
  end

  defp complete_transfer!(host, artifact, trace) do
    complete = %Oll.Protocol.ArtifactTransferComplete{artifact_id: artifact.artifact_id}

    case Host.request(host, {:artifact_complete, complete}, trace) do
      {:artifact_stored, %{artifact_id: artifact_id} = stored}
      when artifact_id == artifact.artifact_id ->
        {:ok, stored}

      _other ->
        raise "host did not acknowledge the stored artifact"
    end
  end

  defp spool_chunks!(io, chunks, host) do
    initial = %{count: 0, size: 0, hash: :crypto.hash_init(:sha256)}

    transfer =
      Enum.reduce(chunks, initial, fn data, transfer ->
        Cancellation.check!(host.cancellation)
        validate_chunk!(data, host.maximum_artifact_chunk_bytes)

        if transfer.count == @maximum_chunk_count do
          raise ArgumentError, "artifact contains too many chunks"
        end

        size = transfer.size + byte_size(data)

        if size > Protocol.maximum_uint64() do
          raise ArgumentError, "artifact exceeds the protocol size range"
        end

        write_chunk!(io, data)

        %{
          count: transfer.count + 1,
          size: size,
          hash: :crypto.hash_update(transfer.hash, data)
        }
      end)

    if transfer.count == 0, do: raise(ArgumentError, "artifact chunks must not be empty")
    %{transfer | hash: :crypto.hash_final(transfer.hash)}
  end

  defp read_chunk!(io) do
    with <<size::unsigned-big-64>> <- IO.binread(io, @spool_header_bytes),
         data when is_binary(data) and byte_size(data) == size <- IO.binread(io, size) do
      data
    else
      _other -> raise "artifact spool is truncated"
    end
  end

  defp validate_descriptor!(%Oll.Protocol.ArtifactDescriptor{} = artifact) do
    artifact_id = artifact.artifact_id && artifact.artifact_id.value
    file_name = artifact.file_name

    valid_file_name =
      is_binary(file_name) and byte_size(file_name) in 1..191 and
        String.valid?(file_name) and
        file_name not in [".", ".."] and not String.contains?(file_name, ["/", <<0>>])

    unless Protocol.valid_uuid_v4?(artifact_id) and valid_file_name and
             is_binary(artifact.media_type) and artifact.media_type != "" and
             String.valid?(artifact.media_type) and
             is_integer(artifact.size_bytes) and
             artifact.size_bytes in 1..Protocol.maximum_uint64() and
             is_binary(artifact.sha256) and
             byte_size(artifact.sha256) == 32 do
      raise ArgumentError, "artifact descriptor is invalid"
    end
  end

  defp validate_descriptor!(_artifact), do: raise(ArgumentError, "artifact descriptor is invalid")

  defp validate_chunk!(data, limit)
       when is_binary(data) and data != "" and byte_size(data) <= limit,
       do: :ok

  defp validate_chunk!(_data, _limit) do
    raise ArgumentError, "artifact chunks must be nonempty binaries within the negotiated limit"
  end

  defp validate_content!(artifact, transfer) do
    unless artifact.size_bytes == transfer.size and artifact.sha256 == transfer.hash do
      raise ArgumentError, "artifact size or SHA-256 does not match its bytes"
    end
  end

  defp with_spool(fun) do
    path = temporary_path()

    case File.open(path, [:read, :write, :binary, :exclusive]) do
      {:ok, io} ->
        # oll plugins are Unix processes. Unlinking immediately gives the spool
        # file kernel-managed lifetime even if a forced job cancellation kills
        # the action before an `after` block can run.
        case File.rm(path) do
          :ok ->
            try do
              fun.(io)
            after
              File.close(io)
            end

          {:error, reason} ->
            File.close(io)
            raise File.Error, reason: reason, action: "unlink artifact spool", path: path
        end

      {:error, :eexist} ->
        with_spool(fun)

      {:error, reason} ->
        raise File.Error, reason: reason, action: "open artifact spool", path: path
    end
  end

  defp temporary_path do
    name =
      "oll-elixir-artifact-" <> Base.url_encode64(:crypto.strong_rand_bytes(18), padding: false)

    Path.join(System.tmp_dir!(), name)
  end

  defp write_chunk!(io, data) do
    case IO.binwrite(io, [<<byte_size(data)::unsigned-big-64>>, data]) do
      :ok -> :ok
      {:error, reason} -> raise "could not write artifact spool: #{format_file_error(reason)}"
    end
  end

  defp rewind!(io) do
    case :file.position(io, :bof) do
      {:ok, _position} -> :ok
      {:error, reason} -> raise "could not rewind artifact spool: #{format_file_error(reason)}"
    end
  end

  defp format_file_error(reason), do: reason |> :file.format_error() |> to_string()
end
