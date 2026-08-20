defmodule Onelastleaf.PluginSDK.SessionTest do
  use Onelastleaf.PluginSDK.SDKCase, async: true

  alias Onelastleaf.PluginSDK.{ActionContext, ActionResult, Plugin, Session, TestTransport}

  test "acknowledges an inactive job ID idempotently", context do
    {state, _transport} =
      session_state(context, fn _context, _arguments -> ActionResult.string("ok") end)

    job_id = uuid(2)

    {:continue, state} = Session.dispatch(state, cancel_envelope(1, job_id))
    assert_cancel_ack(1, job_id)

    {:continue, state} = Session.dispatch(state, cancel_envelope(2, job_id))
    assert_cancel_ack(2, job_id)
    assert state.jobs == %{}
  end

  test "rejects an invalid cancellation job ID", context do
    {state, _transport} =
      session_state(context, fn _context, _arguments -> ActionResult.string("ok") end)

    assert_raise RuntimeError, ~r/cancellation contains an invalid job ID/, fn ->
      Session.dispatch(state, cancel_envelope(1, "not-a-job-id"))
    end
  end

  test "rejects an unspecified cancellation reason", context do
    {state, _transport} =
      session_state(context, fn _context, _arguments -> ActionResult.string("ok") end)

    {:host_envelope, envelope} = cancel_envelope(1, uuid(2))
    request = %{elem(envelope.payload, 1) | reason: :JOB_CANCELLATION_REASON_UNSPECIFIED}
    envelope = %{envelope | payload: {:cancel_job, request}}

    assert_raise RuntimeError, ~r/cancellation contains an invalid reason/, fn ->
      Session.dispatch(state, {:host_envelope, envelope})
    end
  end

  test "rejects malformed job deadlines before accepting work", context do
    {state, _transport} =
      session_state(context, fn _context, _arguments -> ActionResult.string("ok") end)

    {:host_envelope, envelope} = start_envelope(1, uuid(2))

    request = %{
      elem(envelope.payload, 1)
      | deadline: %Google.Protobuf.Timestamp{seconds: 0, nanos: 1_000_000_000}
    }

    envelope = %{envelope | payload: {:start_job, request}}

    assert_raise RuntimeError, ~r/job deadline is not a valid protobuf timestamp/, fn ->
      Session.dispatch(state, {:host_envelope, envelope})
    end

    refute_receive {:transport_send, _envelope, _directive}
  end

  test "does not treat a host request carrying reply_to as a response", context do
    {state, _transport} =
      session_state(context, fn _context, _arguments -> ActionResult.string("ok") end)

    {:host_envelope, envelope} = cancel_envelope(1, uuid(2))
    envelope = %{envelope | reply_to: 42}

    assert_raise RuntimeError, ~r/response uses a host-request payload/, fn ->
      Session.dispatch(state, {:host_envelope, envelope})
    end
  end

  test "requires a reason and valid deadline on shutdown", context do
    {state, _transport} =
      session_state(context, fn _context, _arguments -> ActionResult.string("ok") end)

    request = %Oll.Protocol.ShutdownRequest{reason: "", grace_period_deadline: nil}

    envelope =
      host_envelope(1, {:shutdown, request})

    assert_raise RuntimeError, ~r/shutdown request omitted its reason or valid deadline/, fn ->
      Session.dispatch(state, {:host_envelope, envelope})
    end
  end

  test "schedules a far-future shutdown deadline without overflowing a BEAM timer", context do
    parent = self()

    handler = fn _context, _arguments ->
      send(parent, {:action_started, self()})
      Process.sleep(:infinity)
    end

    {state, _transport} = session_state(context, handler)
    job_id = uuid(5)
    {:continue, state} = Session.dispatch(state, start_envelope(1, job_id))
    assert_receive {:transport_send, %{payload: {:job_accepted, _accepted}}, :ok}
    assert_receive {:action_started, job_pid}

    request = %Oll.Protocol.ShutdownRequest{
      reason: "test",
      grace_period_deadline: %Google.Protobuf.Timestamp{seconds: 253_402_300_799}
    }

    {:continue, state} =
      Session.dispatch(state, {:host_envelope, host_envelope(2, {:shutdown, request})})

    assert %{pid: ^job_pid, status: :stopping, timer: timer} = state.jobs[job_id]
    assert is_reference(timer)
    assert Process.alive?(job_pid)
  end

  test "rejects a HostHello with an invalid effective plugin name", context do
    {state, _transport} =
      session_state(context, fn _context, _arguments -> ActionResult.string("ok") end)

    state = %{
      state
      | phase: :host_hello,
        session_id: "",
        instance_id: "",
        maximum_artifact_chunk_bytes: 0,
        maximum_call_depth: 0,
        maximum_causal_depth: 0
    }

    hello = %Oll.Protocol.HostHello{
      node: %Oll.Protocol.NodeIdentity{
        node_id: %Oll.Protocol.NodeId{value: uuid(1)},
        node_name: %Oll.Protocol.NodeName{value: "host-node"}
      },
      plugin_id: %Oll.Protocol.PluginId{value: "example.session"},
      plugin_name: %Oll.Protocol.PluginName{value: "Bad.Name"},
      maximum_artifact_chunk_bytes: 1_024,
      maximum_call_depth: 8,
      maximum_causal_depth: 8
    }

    envelope = host_envelope(1, {:host_hello, hello})

    assert_raise RuntimeError, ~r/HostHello does not describe/, fn ->
      Session.dispatch(state, {:host_envelope, envelope})
    end
  end

  test "requires SessionReady to preserve the complete handshake trace", context do
    {state, _transport} =
      session_state(context, fn _context, _arguments -> ActionResult.string("ok") end)

    state = %{state | phase: {:host_ready, trace()}}
    changed_trace = %{trace() | task_id: "different-task"}

    envelope = %{
      host_envelope(1, {:ready, %Oll.Protocol.SessionReady{}})
      | trace: changed_trace
    }

    assert_raise RuntimeError, ~r/did not preserve the handshake trace/, fn ->
      Session.dispatch(state, {:host_envelope, envelope})
    end
  end

  test "settles completion crossing cancellation with only an idempotent ACK", context do
    parent = self()

    handler = fn _context, _arguments ->
      send(parent, {:action_started, self()})

      receive do
        :complete -> ActionResult.string("completed")
      end
    end

    {state, _transport} = session_state(context, handler)
    job_id = uuid(3)
    {:continue, state} = Session.dispatch(state, start_envelope(1, job_id))
    assert_receive {:transport_send, %{payload: {:job_accepted, _accepted}}, :ok}
    assert_receive {:action_started, job_pid}

    send(job_pid, :complete)
    assert_receive {:job_outcome, ^job_id, ^job_pid, {:succeeded, _result}} = outcome
    assert_receive {:DOWN, _monitor, :process, ^job_pid, :normal} = down

    # Hold the already-produced completion events while cancellation enters the
    # per-job state machine. This is the crossing that used to emit both paths.
    {:continue, state} = Session.dispatch(state, cancel_envelope(2, job_id))
    {:continue, state} = Session.dispatch(state, outcome)
    {:continue, state} = Session.dispatch(state, down)

    assert_cancel_ack(2, job_id)
    refute_receive {:transport_send, %{payload: {:job_update, _update}}, _directive}
    assert state.jobs == %{}
  end

  test "queues completion before ACK when completion enters the state machine first", context do
    parent = self()

    handler = fn _context, _arguments ->
      send(parent, {:action_started, self()})

      receive do
        :complete -> ActionResult.string("completed")
      end
    end

    {state, _transport} = session_state(context, handler)
    job_id = uuid(8)
    {:continue, state} = Session.dispatch(state, start_envelope(1, job_id))
    assert_receive {:transport_send, %{payload: {:job_accepted, _accepted}}, :ok}
    assert_receive {:action_started, job_pid}

    send(job_pid, :complete)
    assert_receive {:job_outcome, ^job_id, ^job_pid, {:succeeded, _result}} = outcome
    assert_receive {:DOWN, _monitor, :process, ^job_pid, :normal} = down

    {:continue, state} = Session.dispatch(state, outcome)

    assert_receive {:transport_send, %{payload: {:job_update, %{state: :JOB_STATE_SUCCEEDED}}},
                    :ok}

    {:continue, state} = Session.dispatch(state, cancel_envelope(2, job_id))
    assert_cancel_ack(2, job_id)
    {:continue, state} = Session.dispatch(state, down)

    refute_receive {:transport_send, %{payload: {:job_update, _second_update}}, _directive}
    assert state.jobs == %{}
  end

  test "does not acknowledge cooperative cancellation until cleanup and process exit", context do
    parent = self()

    handler = fn action_context, _arguments ->
      send(parent, {:action_started, self()})

      try do
        receive do
          {:oll_cancel, _reference} -> ActionContext.check_cancellation!(action_context)
        end
      after
        send(parent, {:action_cleaned_up, self()})
      end
    end

    {state, _transport} = session_state(context, handler)
    job_id = uuid(4)
    {:continue, state} = Session.dispatch(state, start_envelope(1, job_id))
    assert_receive {:transport_send, %{payload: {:job_accepted, _accepted}}, :ok}
    assert_receive {:action_started, job_pid}

    {:continue, state} = Session.dispatch(state, cancel_envelope(2, job_id))
    assert_receive {:action_cleaned_up, ^job_pid}
    assert_receive {:job_outcome, ^job_id, ^job_pid, :cancelled} = outcome
    assert_receive {:DOWN, _monitor, :process, ^job_pid, :normal} = down

    {:continue, state} = Session.dispatch(state, outcome)
    refute_receive {:transport_send, %{payload: {:cancel_job_acknowledged, _ack}}, _directive}

    {:continue, state} = Session.dispatch(state, down)
    assert_cancel_ack(2, job_id)
    assert state.jobs == %{}
  end

  test "cancellation wakes a host call running in an action child Task", context do
    parent = self()

    handler = fn action_context, _arguments ->
      child =
        Task.async(fn ->
          try do
            ActionContext.get_config(action_context)
          rescue
            Onelastleaf.PluginSDK.CancelledError ->
              send(parent, {:child_cancelled, self()})
              :cancelled
          end
        end)

      send(parent, {:child_started, child.pid})
      :cancelled = Task.await(child)
      ActionContext.check_cancellation!(action_context)
    end

    {state, _transport} = session_state(context, handler)
    job_id = uuid(9)
    {:continue, state} = Session.dispatch(state, start_envelope(1, job_id))
    assert_receive {:transport_send, %{payload: {:job_accepted, _accepted}}, :ok}
    assert_receive {:child_started, child_pid}
    assert_receive {:transport_send, %{payload: {:host_call, _request}}, :ok}

    {:continue, state} = Session.dispatch(state, cancel_envelope(2, job_id))
    assert_receive {:child_cancelled, ^child_pid}
    assert_receive {:job_outcome, ^job_id, job_pid, :cancelled} = outcome
    assert_receive {:DOWN, monitor, :process, ^job_pid, :normal} = down

    {:continue, state} = Session.dispatch(state, outcome)
    refute_receive {:transport_send, %{payload: {:cancel_job_acknowledged, _ack}}, _directive}

    {:continue, state} = Session.dispatch(state, down)
    assert_cancel_ack(2, job_id)
    refute Map.has_key?(state.job_refs, monitor)
    assert state.jobs == %{}
  end

  test "does not ignore a terminal transport failure", context do
    parent = self()

    handler = fn _context, _arguments ->
      send(parent, {:action_started, self()})

      receive do
        :complete -> ActionResult.string("result")
      end
    end

    {state, transport} = session_state(context, handler)
    job_id = uuid(6)
    {:continue, state} = Session.dispatch(state, start_envelope(1, job_id))
    assert_receive {:transport_send, %{payload: {:job_accepted, _accepted}}, :ok}
    assert_receive {:action_started, job_pid}

    TestTransport.fail_next(transport, :closed)
    send(job_pid, :complete)
    assert_receive {:job_outcome, ^job_id, ^job_pid, {:succeeded, _result}} = outcome
    assert_receive {:DOWN, _monitor, :process, ^job_pid, :normal}

    assert_raise RuntimeError, ~r/could not send terminal update for job/, fn ->
      Session.dispatch(state, outcome)
    end
  end

  test "turns an unencodable nested result into a bounded failure", context do
    handler = fn _context, _arguments ->
      %ActionResult{
        value: %Oll.Protocol.ConfigValue{kind: {:string_value, self()}}
      }
    end

    {state, _transport} = session_state(context, handler)
    job_id = uuid(7)
    {:continue, state} = Session.dispatch(state, start_envelope(1, job_id))
    assert_receive {:transport_send, %{payload: {:job_accepted, _accepted}}, :ok}
    assert_receive {:job_outcome, ^job_id, job_pid, {:failed, message}} = outcome
    assert message =~ "action result value is invalid"
    assert_receive {:DOWN, _monitor, :process, ^job_pid, _reason} = down
    {:continue, state} = Session.dispatch(state, outcome)
    {:continue, state} = Session.dispatch(state, down)

    assert_receive {:transport_send,
                    %{
                      payload:
                        {:job_update,
                         %{
                           state: :JOB_STATE_FAILED,
                           error: %{message: "action result value is invalid" <> _rest}
                         }}
                    }, :ok}

    assert state.jobs == %{}
  end

  defp session_state(context, handler) do
    {sender, transport} = start_sender(context)
    job_supervisor = start_supervised!(Task.Supervisor)

    plugin =
      Plugin.new!("example.session", "0.1.0")
      |> Plugin.action("run", "Run a test action", handler)

    state = Session.new_state(plugin, sender, job_supervisor)

    {%{
       state
       | phase: :active,
         session_id: "session",
         instance_id: "instance",
         maximum_artifact_chunk_bytes: 1_024,
         maximum_call_depth: 8,
         maximum_causal_depth: 8
     }, transport}
  end

  defp start_envelope(message_id, job_id) do
    request = %Oll.Protocol.StartJobRequest{
      job_id: %Oll.Protocol.PluginJobId{value: job_id},
      invocation: {:action, %Oll.Protocol.ActionInvocation{action: "run", arguments: []}}
    }

    {:host_envelope, host_envelope(message_id, {:start_job, request})}
  end

  defp cancel_envelope(message_id, job_id) do
    request = %Oll.Protocol.CancelJobRequest{
      job_id: %Oll.Protocol.PluginJobId{value: job_id},
      reason: :JOB_CANCELLATION_REASON_USER_REQUEST
    }

    {:host_envelope, host_envelope(message_id, {:cancel_job, request})}
  end

  defp host_envelope(message_id, payload) do
    %Oll.Protocol.PluginEnvelope{
      message_id: message_id,
      session_id: "session",
      plugin_instance_id: "instance",
      trace: trace(),
      payload: payload
    }
  end

  defp assert_cancel_ack(reply_to, job_id) do
    assert_receive {:transport_send,
                    %{
                      reply_to: ^reply_to,
                      payload:
                        {:cancel_job_acknowledged,
                         %{job_id: %Oll.Protocol.PluginJobId{value: ^job_id}}}
                    }, :ok}
  end
end
