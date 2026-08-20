defmodule Onelastleaf.PluginSDK.SenderTest do
  use Onelastleaf.PluginSDK.SDKCase, async: true

  alias Onelastleaf.PluginSDK.{Cancellation, Protocol, Sender, TestTransport}

  @queue_wait_attempts 1_000

  setup context do
    {sender, transport} = start_sender(context)
    %{sender: sender, transport: transport}
  end

  test "registers a host request before sending and routes its exact response", %{sender: sender} do
    parent = self()

    caller =
      spawn(fn ->
        {:ok, message_id} =
          Sender.send_request(
            sender,
            {:host_call, %Oll.Protocol.HostCallRequest{}},
            trace()
          )

        send(parent, {:request_started, self(), message_id})

        receive do
          {:oll_host_response, ^message_id, payload} ->
            send(parent, {:request_completed, self(), payload})
        end
      end)

    assert_receive {:transport_send, request, :ok}
    request_message_id = request.message_id
    assert_receive {:request_started, ^caller, ^request_message_id}
    payload = {:host_result, %Oll.Protocol.HostCallResponse{}}

    assert :ok = Sender.deliver_response(sender, response(request, payload))
    assert_receive {:request_completed, ^caller, ^payload}
  end

  test "rejects a response that changes any field of the request trace", %{sender: sender} do
    parent = self()

    caller =
      spawn(fn ->
        result =
          Sender.send_request(sender, {:host_call, %Oll.Protocol.HostCallRequest{}}, trace())

        send(parent, {:request_started, self(), result})

        receive do
          :stop -> :ok
        end
      end)

    assert_receive {:transport_send, request, :ok}
    assert_receive {:request_started, ^caller, {:ok, _message_id}}

    changed_trace = %{request.trace | call_depth: request.trace.call_depth + 1}

    mismatched = %{
      response(request, {:host_result, %Oll.Protocol.HostCallResponse{}})
      | trace: changed_trace
    }

    assert {:error, :trace_mismatch} = Sender.deliver_response(sender, mismatched)
    send(caller, :stop)
  end

  test "rejects a queued job send when cancellation closes its scope", %{
    sender: sender,
    transport: transport
  } do
    cancellation = Cancellation.new()
    block = TestTransport.block_next(transport)

    first =
      Task.async(fn ->
        Sender.send(sender, {:log, %Oll.Protocol.LogRecord{message: "first"}}, trace())
      end)

    assert_receive {:transport_send, %{payload: {:log, %{message: "first"}}}, {:block, ^block}}
    assert_receive {:transport_blocked, sender_pid, ^block}

    second =
      Task.async(fn ->
        Sender.send(
          sender,
          {:log, %Oll.Protocol.LogRecord{message: "cancelled"}},
          trace(),
          scope: cancellation
        )
      end)

    wait_for_queued_call(sender.pid)
    :ok = Cancellation.cancel(cancellation)
    send(sender_pid, {:release_transport, block})

    assert {:ok, _message_id} = Task.await(first)
    assert {:error, :job_finished} = Task.await(second)
    refute_receive {:transport_send, %{payload: {:log, %{message: "cancelled"}}}, _directive}
  end

  test "reserves the ordered path for session control messages", %{sender: sender} do
    :atomics.put(sender.admission, 1, Protocol.maximum_queued_sends())

    assert {:error, :output_queue_full} =
             Sender.send(sender, {:log, %Oll.Protocol.LogRecord{}}, trace())

    assert {:ok, _message_id} =
             Sender.send_control(sender, {:heartbeat, %Oll.Protocol.Heartbeat{nonce: 1}}, trace())

    :atomics.put(sender.admission, 1, 0)
    assert_receive {:transport_send, %{payload: {:heartbeat, %{nonce: 1}}}, :ok}
  end

  test "stop aborts a transport write whose caller has gone away", %{
    sender: sender,
    transport: transport
  } do
    block = TestTransport.block_next(transport)

    caller =
      spawn(fn ->
        Sender.send(sender, {:log, %Oll.Protocol.LogRecord{message: "blocked"}}, trace())
      end)

    assert_receive {:transport_send, _envelope, {:block, ^block}}
    assert_receive {:transport_blocked, _sender_pid, ^block}
    Process.exit(caller, :kill)

    stop = Task.async(fn -> Sender.stop(sender) end)
    assert :ok = Task.await(stop, 1_000)
    refute Process.alive?(sender.pid)
  end

  test "closing a job scope fails promptly when the ordered sender is blocked", %{
    sender: sender,
    transport: transport
  } do
    cancellation = Cancellation.new()
    block = TestTransport.block_next(transport)

    caller =
      spawn(fn ->
        Sender.send(sender, {:log, %Oll.Protocol.LogRecord{message: "blocked"}}, trace())
      end)

    assert_receive {:transport_send, _envelope, {:block, ^block}}
    assert_receive {:transport_blocked, _sender_pid, ^block}
    Process.exit(caller, :kill)

    close = Task.async(fn -> Sender.close_scope(sender, cancellation) end)
    assert {:error, :sender_unresponsive} = Task.await(close, 1_000)
    assert Cancellation.cancelled?(cancellation)
  end

  defp wait_for_queued_call(sender, attempts \\ @queue_wait_attempts)

  defp wait_for_queued_call(_sender, 0), do: flunk("scoped send was not queued")

  defp wait_for_queued_call(sender, attempts) do
    case Process.info(sender, :message_queue_len) do
      {:message_queue_len, length} when length > 0 ->
        :ok

      _other ->
        Process.sleep(1)
        wait_for_queued_call(sender, attempts - 1)
    end
  end
end
