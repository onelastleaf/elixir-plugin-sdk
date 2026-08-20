defmodule Onelastleaf.PluginSDK.ArtifactTransferTest do
  use Onelastleaf.PluginSDK.SDKCase, async: true

  alias Onelastleaf.PluginSDK.{ActionContext, ActionResult, Cancellation, Host, Sender}

  setup context do
    {sender, _transport} = start_sender(context)
    cancellation = Cancellation.new()

    host = %Host{
      sender: sender,
      maximum_artifact_chunk_bytes: 8,
      maximum_call_depth: 8,
      cancellation: cancellation
    }

    action_context = %ActionContext{
      job_id: uuid(7),
      trace: trace(),
      cancellation: cancellation,
      host: host,
      parent_call_id: 1
    }

    %{action_context: action_context, sender: sender}
  end

  test "spools a lazy enumerable once and reports only the acknowledged artifact", context do
    chunks = ["artifact", " payload"]
    bytes = IO.iodata_to_binary(chunks)
    artifact = descriptor(bytes)
    parent = self()

    lazy_chunks =
      Stream.map(chunks, fn chunk ->
        send(parent, {:chunk_enumerated, chunk})
        chunk
      end)

    task =
      Task.async(fn ->
        action_context = ActionContext.initialize_job_state(context.action_context)

        transfer =
          Task.async(fn ->
            ActionContext.store_artifact(action_context, artifact, lazy_chunks)
          end)

        result = Task.await(transfer)
        terminal = ActionResult.string("stored") |> ActionResult.with_artifacts([artifact])
        :ok = ActionContext.validate_result!(action_context, terminal)
        {result, terminal}
      end)

    assert_receive {:chunk_enumerated, "artifact"}
    assert_receive {:chunk_enumerated, " payload"}

    assert_receive {:transport_send,
                    %{
                      payload:
                        {:artifact_start,
                         %{artifact: ^artifact, chunk_count: 2, job_id: %{value: job_id}}}
                    } = start_request, :ok}

    assert job_id == context.action_context.job_id

    accepted =
      {:artifact_accepted,
       %Oll.Protocol.ArtifactTransferAccepted{artifact_id: artifact.artifact_id}}

    assert :ok = Sender.deliver_response(context.sender, response(start_request, accepted))

    assert_receive {:transport_send,
                    %{payload: {:artifact_chunk, %{chunk_index: 0, data: "artifact"}}}, :ok}

    assert_receive {:transport_send,
                    %{payload: {:artifact_chunk, %{chunk_index: 1, data: " payload"}}}, :ok}

    assert_receive {:transport_send,
                    %{payload: {:artifact_complete, %{artifact_id: artifact_id}}} =
                      complete_request, :ok}

    assert artifact_id == artifact.artifact_id
    stored = {:artifact_stored, %Oll.Protocol.ArtifactStored{artifact_id: artifact.artifact_id}}
    assert :ok = Sender.deliver_response(context.sender, response(complete_request, stored))

    assert {{:ok, %Oll.Protocol.ArtifactStored{}}, %ActionResult{artifacts: [^artifact]}} =
             Task.await(task)
  end

  test "rejects content that does not match its descriptor before contacting oll", context do
    artifact = descriptor("declared")

    assert_raise ArgumentError, ~r/size or SHA-256/, fn ->
      ActionContext.store_artifact(context.action_context, artifact, ["altered!"])
    end

    refute_receive {:transport_send, _envelope, _directive}
  end

  test "rejects unsafe artifact file names", context do
    bytes = "contents"
    artifact = %{descriptor(bytes) | file_name: "../result.txt"}

    assert_raise ArgumentError, ~r/descriptor is invalid/, fn ->
      ActionContext.store_artifact(context.action_context, artifact, [bytes])
    end

    refute_receive {:transport_send, _envelope, _directive}
  end

  test "rejects artifact text fields that are not UTF-8", context do
    bytes = "contents"
    artifact = %{descriptor(bytes) | media_type: <<255>>}

    assert_raise ArgumentError, ~r/descriptor is invalid/, fn ->
      ActionContext.store_artifact(context.action_context, artifact, [bytes])
    end

    refute_receive {:transport_send, _envelope, _directive}
  end

  defp descriptor(bytes) do
    %Oll.Protocol.ArtifactDescriptor{
      artifact_id: %Oll.Protocol.PluginArtifactId{value: uuid(8)},
      file_name: "result.txt",
      media_type: "text/plain",
      size_bytes: byte_size(bytes),
      sha256: :crypto.hash(:sha256, bytes)
    }
  end
end
