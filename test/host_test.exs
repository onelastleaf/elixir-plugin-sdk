defmodule Onelastleaf.PluginSDK.HostTest do
  use Onelastleaf.PluginSDK.SDKCase, async: true

  alias Onelastleaf.PluginSDK.{Cancellation, CancelledError, Host, Sender}

  setup context do
    {sender, _transport} = start_sender(context)
    cancellation = Cancellation.new()

    host = %Host{
      sender: sender,
      maximum_artifact_chunk_bytes: 1_024,
      maximum_call_depth: 8,
      cancellation: cancellation
    }

    %{sender: sender, cancellation: cancellation, host: host}
  end

  test "cancels a blocked host call and ignores its late response", context do
    task =
      Task.async(fn ->
        try do
          Host.request(
            context.host,
            {:host_call, %Oll.Protocol.HostCallRequest{}},
            trace()
          )
        rescue
          CancelledError -> :cancelled
        end
      end)

    assert_receive {:transport_send, request, :ok}
    :ok = Cancellation.cancel(context.cancellation, task.pid)
    assert Task.await(task) == :cancelled

    late = response(request, {:host_result, %Oll.Protocol.HostCallResponse{}})
    assert :stale = Sender.deliver_response(context.sender, late)
  end

  test "rejects a host-call response with the wrong result variant", context do
    task = Task.async(fn -> Host.get_config(context.host, nil, trace()) end)
    assert_receive {:transport_send, request, :ok}

    wrong_result = %Oll.Protocol.HostCallResponse{
      result: {:invoke_config_function, %Oll.Protocol.InvokeConfigFunctionResponse{}}
    }

    assert :ok =
             Sender.deliver_response(
               context.sender,
               response(request, {:host_result, wrong_result})
             )

    assert Task.await(task) == {:error, :unexpected_host_response}
  end

  test "waits safely when a job deadline exceeds the BEAM timer range", context do
    host = %{
      context.host
      | deadline: %Google.Protobuf.Timestamp{seconds: 253_402_300_799}
    }

    task =
      Task.async(fn ->
        try do
          Host.request(host, {:host_call, %Oll.Protocol.HostCallRequest{}}, trace())
        rescue
          CancelledError -> :cancelled
        end
      end)

    assert_receive {:transport_send, _request, :ok}
    assert Task.yield(task, 20) == nil

    :ok = Cancellation.cancel(context.cancellation, task.pid)
    assert Task.await(task) == :cancelled
  end

  test "rejects invalid structured logs before sending them", context do
    function = %Oll.Protocol.ConfigValue{
      kind:
        {:function_value,
         %Oll.Protocol.ConfigFunctionRef{session_id: "session", function_id: "function"}}
    }

    assert_raise ArgumentError, ~r/log fields are invalid/, fn ->
      Host.log(
        context.host,
        :LOG_LEVEL_INFO,
        "test",
        "message",
        %{"function" => function},
        trace()
      )
    end

    refute_receive {:transport_send, _envelope, _directive}
  end
end
