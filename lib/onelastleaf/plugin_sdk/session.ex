defmodule Onelastleaf.PluginSDK.Session.JobEntry do
  @moduledoc false

  @enforce_keys [:pid, :cancellation, :trace]
  defstruct [
    :pid,
    :cancellation,
    :trace,
    :timer,
    :outcome,
    status: :running,
    cancellation_requests: []
  ]
end

defmodule Onelastleaf.PluginSDK.Session.State do
  @moduledoc false

  @enforce_keys [:plugin, :sender, :job_supervisor, :sender_monitor]
  defstruct [
    :plugin,
    :sender,
    :job_supervisor,
    :sender_monitor,
    :shutdown_request,
    phase: :host_hello,
    session_id: "",
    instance_id: "",
    last_host_message_id: 0,
    maximum_artifact_chunk_bytes: 0,
    maximum_call_depth: 0,
    maximum_causal_depth: 0,
    jobs: %{},
    job_refs: %{}
  ]
end

defmodule Onelastleaf.PluginSDK.Session do
  @moduledoc false

  alias Onelastleaf.PluginSDK.{ActionContext, Cancellation, Host, Job, Protocol, Sender}
  alias Onelastleaf.PluginSDK.Session.{JobEntry, State}

  @doc false
  def new_state(plugin, sender, job_supervisor) do
    %State{
      plugin: plugin,
      sender: sender,
      job_supervisor: job_supervisor,
      sender_monitor: Process.monitor(sender.pid)
    }
  end

  @doc false
  def dispatch(%State{} = state, {:host_envelope, envelope}) do
    state
    |> validate_envelope!(envelope)
    |> handle_envelope(envelope)
  end

  def dispatch(%State{} = state, {:job_outcome, job_id, pid, outcome}) do
    case Map.fetch(state.jobs, job_id) do
      {:ok, %JobEntry{pid: ^pid, outcome: nil} = job} ->
        finish_job_outcome(state, job_id, job, outcome)

      _other ->
        {:continue, state}
    end
  end

  def dispatch(%State{} = state, {:DOWN, monitor, :process, _pid, reason}) do
    cond do
      monitor == state.sender_monitor ->
        raise "ordered sender exited: #{inspect(reason)}"

      true ->
        finish_monitored_job(state, monitor, reason)
    end
  end

  def dispatch(%State{} = state, {:force_cancel, job_id, pid}) do
    case Map.fetch(state.jobs, job_id) do
      {:ok, %JobEntry{pid: ^pid, status: status} = job}
      when status in [:cancelling, :stopping] ->
        Process.exit(pid, :kill)
        {:continue, %{state | jobs: Map.put(state.jobs, job_id, %{job | timer: nil})}}

      _other ->
        {:continue, state}
    end
  end

  def dispatch(%State{} = state, {:force_cancel_at, job_id, pid, deadline}) do
    case Map.fetch(state.jobs, job_id) do
      {:ok, %JobEntry{pid: ^pid, status: :stopping} = job} ->
        case Protocol.milliseconds_until!(deadline) do
          0 ->
            Process.exit(pid, :kill)
            {:continue, %{state | jobs: Map.put(state.jobs, job_id, %{job | timer: nil})}}

          remaining ->
            timer = schedule_force_cancel_at(job_id, pid, deadline, remaining)
            {:continue, %{state | jobs: Map.put(state.jobs, job_id, %{job | timer: timer})}}
        end

      _other ->
        {:continue, state}
    end
  end

  defp handle_envelope(state, %{reply_to: reply_to} = envelope) when is_integer(reply_to) do
    if reply_to == 0, do: protocol!("response reply_to must be nonzero")

    unless response_payload?(envelope.payload),
      do: protocol!("response uses a host-request payload")

    case Sender.deliver_response(state.sender, envelope) do
      :ok -> {:continue, state}
      :stale -> {:continue, state}
      {:error, :trace_mismatch} -> protocol!("response trace context differs")
    end
  end

  defp handle_envelope(%{phase: :host_hello} = state, %{payload: {:host_hello, hello}} = envelope) do
    if envelope.session_id == "" or envelope.plugin_instance_id == "",
      do: protocol!("HostHello envelope omitted its session or instance identity")

    validate_host_hello!(state.plugin.id, hello)

    if envelope.trace.call_depth > hello.maximum_call_depth or
         envelope.trace.causal_depth > hello.maximum_causal_depth,
       do: protocol!("HostHello exceeds a negotiated trace depth limit")

    :ok = Sender.configure(state.sender, envelope.session_id, envelope.plugin_instance_id)

    actions =
      state.plugin.actions
      |> Enum.sort_by(&elem(&1, 0))
      |> Enum.map(fn {name, {description, _handler}} ->
        %Oll.Protocol.ActionDescriptor{name: name, description: description}
      end)

    reply = %Oll.Protocol.PluginHello{
      plugin_id: %Oll.Protocol.PluginId{value: state.plugin.id},
      plugin_name: hello.plugin_name,
      actions: actions,
      plugin_version: state.plugin.version
    }

    send!(state.sender, {:plugin_hello, reply}, envelope.trace)

    {:continue,
     %{
       state
       | phase: {:host_ready, envelope.trace},
         session_id: envelope.session_id,
         instance_id: envelope.plugin_instance_id,
         maximum_artifact_chunk_bytes: hello.maximum_artifact_chunk_bytes,
         maximum_call_depth: hello.maximum_call_depth,
         maximum_causal_depth: hello.maximum_causal_depth
     }}
  end

  defp handle_envelope(
         %{phase: {:host_ready, expected_trace}} = state,
         %{payload: {:ready, _}} = envelope
       ) do
    unless envelope.trace == expected_trace,
      do: protocol!("SessionReady did not preserve the handshake trace")

    send!(state.sender, {:ready, %Oll.Protocol.SessionReady{}}, envelope.trace)
    {:continue, %{state | phase: :active}}
  end

  defp handle_envelope(%{phase: :active} = state, %{payload: {:start_job, request}} = envelope) do
    start_job(state, request, envelope)
  end

  defp handle_envelope(%{phase: :active} = state, %{payload: {:cancel_job, request}} = envelope) do
    cancel_job(state, request, envelope)
  end

  defp handle_envelope(
         %{phase: :shutting_down} = state,
         %{payload: {:cancel_job, request}} = envelope
       ) do
    cancel_job(state, request, envelope)
  end

  defp handle_envelope(%{phase: phase} = state, %{payload: {:heartbeat, value}} = envelope)
       when phase in [:active, :shutting_down] do
    send!(state.sender, {:heartbeat, value}, envelope.trace, reply_to: envelope.message_id)
    {:continue, state}
  end

  defp handle_envelope(
         %{phase: :active} = state,
         %{payload: {:shutdown, request}} = envelope
       ) do
    begin_shutdown(state, request, envelope)
  end

  defp handle_envelope(_state, %{payload: {:protocol_error, error}}) do
    raise "host protocol error: #{error.message}"
  end

  defp handle_envelope(_state, _envelope), do: protocol!("unexpected host message")

  defp start_job(state, request, envelope) do
    job_id = request.job_id && request.job_id.value

    unless Protocol.valid_optional_timestamp?(request.deadline),
      do: protocol!("job deadline is not a valid protobuf timestamp")

    invocation =
      case request.invocation do
        {:action, action} -> action
        _other -> nil
      end

    with true <- Protocol.valid_uuid_v4?(job_id),
         false <- Map.has_key?(state.jobs, job_id),
         %Oll.Protocol.ActionInvocation{} <- invocation,
         {_, _} = action <- Map.get(state.plugin.actions, invocation.action) do
      accepted = %Oll.Protocol.JobAccepted{job_id: request.job_id}

      send!(state.sender, {:job_accepted, accepted}, envelope.trace,
        reply_to: envelope.message_id
      )

      cancellation = Cancellation.new()

      host = %Host{
        sender: state.sender,
        maximum_artifact_chunk_bytes: state.maximum_artifact_chunk_bytes,
        maximum_call_depth: state.maximum_call_depth,
        cancellation: cancellation,
        deadline: request.deadline
      }

      context = %ActionContext{
        job_id: job_id,
        deadline: request.deadline,
        trace: envelope.trace,
        cancellation: cancellation,
        host: host,
        parent_call_id: envelope.message_id
      }

      start_job_task(state, action, context, invocation)
    else
      _other -> protocol!("unsupported, unknown, or duplicate job invocation")
    end
  end

  defp start_job_task(state, action, context, invocation) do
    owner = self()

    {:ok, pid} =
      Task.Supervisor.start_child(state.job_supervisor, fn ->
        Job.run(owner, action, context, invocation)
      end)

    monitor = Process.monitor(pid)

    job = %JobEntry{
      pid: pid,
      cancellation: context.cancellation,
      trace: context.trace
    }

    {:continue,
     %{
       state
       | jobs: Map.put(state.jobs, context.job_id, job),
         job_refs: Map.put(state.job_refs, monitor, context.job_id)
     }}
  end

  defp cancel_job(state, request, envelope) do
    job_id = request.job_id && request.job_id.value

    unless Protocol.valid_uuid_v4?(job_id),
      do: protocol!("cancellation contains an invalid job ID")

    unless request.reason in [
             :JOB_CANCELLATION_REASON_USER_REQUEST,
             :JOB_CANCELLATION_REASON_DEADLINE
           ],
           do: protocol!("cancellation contains an invalid reason")

    cancellation_request = %{
      job_id: request.job_id,
      message_id: envelope.message_id,
      trace: envelope.trace
    }

    case Map.fetch(state.jobs, job_id) do
      :error ->
        acknowledge_cancellation!(state.sender, cancellation_request)
        {:continue, state}

      {:ok, %JobEntry{status: :running} = job} ->
        job = request_job_stop(state.sender, job_id, job, :cancelling, cancellation_request)
        {:continue, %{state | jobs: Map.put(state.jobs, job_id, job)}}

      {:ok, %JobEntry{status: status}} when status in [:terminal_queued, :cancelled_outcome] ->
        acknowledge_cancellation!(state.sender, cancellation_request)
        {:continue, state}

      {:ok, %JobEntry{} = job} ->
        job = %{job | cancellation_requests: [cancellation_request | job.cancellation_requests]}
        {:continue, %{state | jobs: Map.put(state.jobs, job_id, job)}}
    end
  end

  defp begin_shutdown(state, request, envelope) do
    unless request.reason != "" and Protocol.valid_timestamp?(request.grace_period_deadline),
      do: protocol!("shutdown request omitted its reason or valid deadline")

    state = %{state | phase: :shutting_down, shutdown_request: envelope}

    jobs =
      Map.new(state.jobs, fn {job_id, job} ->
        job =
          if job.status in [:terminal_queued, :cancelled_outcome] do
            job
          else
            cancel_timer(job.timer)

            request_job_stop_at(
              state.sender,
              job_id,
              %{job | timer: nil},
              :stopping,
              request.grace_period_deadline
            )
          end

        {job_id, job}
      end)

    maybe_finish_shutdown(%{state | jobs: jobs})
  end

  defp request_job_stop(sender, job_id, job, status, cancellation_request) do
    request_job_stop(
      sender,
      job_id,
      job,
      status,
      cancellation_request,
      Protocol.cancellation_grace_ms()
    )
  end

  defp request_job_stop(sender, job_id, job, status, cancellation_request, timeout) do
    close_job_scope!(sender, job.cancellation, job.pid)

    timer =
      job.timer ||
        Process.send_after(
          self(),
          {:force_cancel, job_id, job.pid},
          timeout
        )

    requests =
      if cancellation_request,
        do: [cancellation_request | job.cancellation_requests],
        else: job.cancellation_requests

    %{job | status: status, timer: timer, cancellation_requests: requests}
  end

  defp request_job_stop_at(sender, job_id, job, status, deadline) do
    close_job_scope!(sender, job.cancellation, job.pid)
    remaining = Protocol.milliseconds_until!(deadline)
    timer = job.timer || schedule_force_cancel_at(job_id, job.pid, deadline, remaining)
    %{job | status: status, timer: timer}
  end

  defp schedule_force_cancel_at(job_id, pid, deadline, remaining) do
    Process.send_after(
      self(),
      {:force_cancel_at, job_id, pid, deadline},
      Protocol.timer_delay(remaining)
    )
  end

  defp finish_monitored_job(state, monitor, reason) do
    case Map.pop(state.job_refs, monitor) do
      {nil, _job_refs} ->
        {:continue, state}

      {job_id, job_refs} ->
        job = Map.fetch!(state.jobs, job_id)
        cancel_timer(job.timer)
        close_job_scope!(state.sender, job.cancellation)

        state =
          case job.status do
            :running -> finish_completed_job(state, job_id, job, reason)
            status when status in [:cancelling, :stopping] -> acknowledge_all!(state, job)
            status when status in [:terminal_queued, :cancelled_outcome] -> state
          end

        state = %{state | jobs: Map.delete(state.jobs, job_id), job_refs: job_refs}
        maybe_finish_shutdown(state)
    end
  end

  defp finish_completed_job(state, job_id, %{trace: trace}, reason) do
    send_terminal!(state.sender, job_id, Job.exited_update(job_id, reason), trace)
    state
  end

  defp finish_job_outcome(state, job_id, job, outcome) do
    job = %{job | outcome: outcome}

    job =
      if job.status == :running do
        close_job_scope!(state.sender, job.cancellation)

        case outcome do
          :cancelled ->
            %{job | status: :cancelled_outcome}

          terminal ->
            send_terminal!(state.sender, job_id, Job.terminal_update(job_id, terminal), job.trace)
            %{job | status: :terminal_queued}
        end
      else
        job
      end

    {:continue, %{state | jobs: Map.put(state.jobs, job_id, job)}}
  end

  defp acknowledge_all!(state, job) do
    job.cancellation_requests
    |> Enum.reverse()
    |> Enum.each(&acknowledge_cancellation!(state.sender, &1))

    state
  end

  defp close_job_scope!(sender, cancellation, job_pid \\ nil) do
    case Sender.close_scope(sender, cancellation, job_pid) do
      :ok -> :ok
      {:error, reason} -> raise "could not close job output scope: #{inspect(reason)}"
    end
  end

  defp acknowledge_cancellation!(sender, request) do
    acknowledgement = %Oll.Protocol.CancelJobAcknowledged{job_id: request.job_id}

    send!(sender, {:cancel_job_acknowledged, acknowledgement}, request.trace,
      reply_to: request.message_id
    )
  end

  defp maybe_finish_shutdown(%{phase: :shutting_down, jobs: jobs} = state)
       when map_size(jobs) == 0 do
    envelope = state.shutdown_request

    send!(
      state.sender,
      {:shutdown_acknowledged, %Oll.Protocol.ShutdownAcknowledged{}},
      envelope.trace,
      reply_to: envelope.message_id
    )

    {:stop, state}
  end

  defp maybe_finish_shutdown(state), do: {:continue, state}

  defp send_terminal!(sender, job_id, update, trace) do
    case Sender.send_control(sender, {:job_update, update}, trace) do
      {:ok, _message_id} ->
        :ok

      {:error, reason} ->
        raise "could not send terminal update for job #{job_id}: #{inspect(reason)}"
    end
  end

  defp send!(sender, payload, trace, options \\ []) do
    case Sender.send_control(sender, payload, trace, options) do
      {:ok, message_id} -> message_id
      {:error, reason} -> raise "could not send plugin message: #{inspect(reason)}"
    end
  end

  defp validate_envelope!(state, envelope) do
    if envelope.message_id <= state.last_host_message_id,
      do: protocol!("host message IDs must be nonzero and strictly increasing")

    if is_nil(envelope.trace) or envelope.trace.correlation_id == "",
      do: protocol!("host omitted correlation context")

    if state.session_id != "" and
         (envelope.session_id != state.session_id or
            envelope.plugin_instance_id != state.instance_id),
       do: protocol!("host envelope belongs to another plugin instance")

    if state.maximum_call_depth != 0 and
         envelope.trace.call_depth > state.maximum_call_depth,
       do: protocol!("host envelope exceeds maximum call depth")

    if state.maximum_causal_depth != 0 and
         envelope.trace.causal_depth > state.maximum_causal_depth,
       do: protocol!("host envelope exceeds maximum causal depth")

    %{state | last_host_message_id: envelope.message_id}
  end

  defp validate_host_hello!(plugin_id, hello) do
    valid =
      hello.node != nil and hello.node.node_id != nil and hello.node.node_name != nil and
        Protocol.valid_uuid_v4?(hello.node.node_id.value) and
        Protocol.valid_node_name?(hello.node.node_name.value) and hello.plugin_id != nil and
        hello.plugin_id.value == plugin_id and hello.plugin_name != nil and
        Protocol.valid_plugin_name?(hello.plugin_name.value) and
        hello.maximum_call_depth > 0 and hello.maximum_causal_depth > 0 and
        hello.maximum_artifact_chunk_bytes > 0

    unless valid, do: protocol!("HostHello does not describe the expected plugin instance")
  end

  defp cancel_timer(nil), do: :ok

  defp cancel_timer(timer) do
    Process.cancel_timer(timer, async: true, info: false)
    :ok
  end

  defp response_payload?({kind, _payload}) do
    kind in [:host_result, :protocol_error, :artifact_accepted, :artifact_stored]
  end

  defp response_payload?(_payload), do: false

  defp protocol!(message), do: raise("plugin protocol violation: #{message}")
end
