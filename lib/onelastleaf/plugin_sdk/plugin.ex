defmodule Onelastleaf.PluginSDK.Plugin do
  @moduledoc "A configured plugin and its long-lived oll runtime session."

  alias Onelastleaf.PluginSDK.{ActionContext, ActionResult, Sender}

  defstruct [:id, :version, actions: %{}]

  @fingerprint Base.decode16!("9B236B37455965858413F5717A88E28568A459E81E87A28FF77BE8845BCFF75A")
  @maximum_envelope_bytes 64 * 1024 * 1024
  @plugin_id ~r/^(?=.{3,191}$)[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+$/
  @uuid_v4 ~r/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/

  def new!(id, version) when is_binary(id) and is_binary(version) do
    unless Regex.match?(@plugin_id, id), do: raise(ArgumentError, "invalid plugin ID")
    if version == "", do: raise(ArgumentError, "plugin version must not be empty")
    %__MODULE__{id: id, version: version}
  end

  def action(%__MODULE__{} = plugin, name, description, handler)
      when is_binary(name) and is_binary(description) and is_function(handler, 2) do
    if name == "" or Map.has_key?(plugin.actions, name) do
      raise ArgumentError, "action names must be nonempty and unique"
    end

    %{plugin | actions: Map.put(plugin.actions, name, {description, handler})}
  end

  def run!(%__MODULE__{} = plugin) do
    endpoint = System.fetch_env!("OLL_PLUGIN_ENDPOINT") |> parse_endpoint!()

    {:ok, channel} =
      GRPC.Stub.connect(endpoint.target,
        adapter: GRPC.Client.Adapters.Mint,
        adapter_opts: [protocols: [:http2]]
      )

    stream = Oll.Protocol.PluginRuntime.Stub.connect(channel, timeout: :infinity)
    {:ok, sender} = Sender.start_link(stream)
    owner = self()

    receiver =
      Task.async(fn ->
        case GRPC.Stub.recv(stream, timeout: :infinity) do
          {:ok, enumerable} ->
            Enum.each(enumerable, fn
              {:ok, envelope} -> send(owner, {:host_envelope, envelope})
              {:error, error} -> send(owner, {:host_stream_error, error})
            end)

          {:error, error} ->
            send(owner, {:host_stream_error, error})
        end

        send(owner, :host_stream_closed)
      end)

    liveness =
      Task.async(fn ->
        IO.binread(:stdio, :eof)
        send(owner, :parent_eof)
      end)

    state = %{
      plugin: plugin,
      sender: sender,
      phase: :host_hello,
      session_id: "",
      instance_id: "",
      last_host_message_id: 0,
      pending: %{},
      pending_refs: %{},
      maximum_artifact_chunk_bytes: 0,
      maximum_call_depth: 0,
      maximum_causal_depth: 0,
      jobs: %{}
    }

    try do
      loop(state)
    after
      Task.shutdown(receiver, :brutal_kill)
      Task.shutdown(liveness, :brutal_kill)
      GRPC.Stub.disconnect(channel)
    end
  end

  defp loop(state) do
    receive do
      {:host_envelope, envelope} ->
        try do
          case handle_envelope(validate_envelope!(state, envelope), envelope) do
            {:continue, state} -> loop(state)
            {:stop, _state} -> :ok
          end
        rescue
          error ->
            cancel_all(state.jobs)
            reraise error, __STACKTRACE__
        end

      {:register_pending, message_id, pid, correlation_id, acknowledger, registration} ->
        if Map.has_key?(state.pending, message_id), do: protocol!("duplicate pending message ID")
        monitor = Process.monitor(pid)
        send(acknowledger, {:pending_registered, registration, message_id})

        loop(%{
          state
          | pending: Map.put(state.pending, message_id, {pid, correlation_id, monitor}),
            pending_refs: Map.put(state.pending_refs, monitor, message_id)
        })

      {:unregister_pending, message_id} ->
        loop(remove_pending(state, message_id))

      {:DOWN, monitor, :process, _pid, _reason} ->
        case Map.pop(state.pending_refs, monitor) do
          {nil, _} ->
            loop(state)

          {message_id, pending_refs} ->
            loop(%{
              state
              | pending: Map.delete(state.pending, message_id),
                pending_refs: pending_refs
            })
        end

      {:job_finished, job_id} ->
        loop(%{state | jobs: Map.delete(state.jobs, job_id)})

      {:host_stream_error, error} ->
        cancel_all(state.jobs)
        raise "host stream failed: #{inspect(error)}"

      :host_stream_closed ->
        cancel_all(state.jobs)
        raise "host closed the plugin stream"

      :parent_eof ->
        cancel_all(state.jobs)
        :ok
    end
  end

  defp handle_envelope(state, %{reply_to: reply_to} = envelope) when is_integer(reply_to) do
    case Map.pop(state.pending, reply_to) do
      {nil, _} ->
        protocol!("response names no pending plugin request")

      {{pid, correlation_id, monitor}, pending} ->
        if envelope.trace.correlation_id != correlation_id,
          do: protocol!("response correlation context differs")

        Process.demonitor(monitor, [:flush])
        send(pid, {:oll_host_response, reply_to, envelope.payload})

        {:continue,
         %{state | pending: pending, pending_refs: Map.delete(state.pending_refs, monitor)}}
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
      protocol_schema_sha256: @fingerprint,
      actions: actions,
      plugin_version: state.plugin.version
    }

    {:ok, _} = Sender.send(state.sender, {:plugin_hello, reply}, envelope.trace)

    {:continue,
     %{
       state
       | phase: {:host_ready, envelope.trace.correlation_id},
         session_id: envelope.session_id,
         instance_id: envelope.plugin_instance_id,
         maximum_artifact_chunk_bytes: hello.maximum_artifact_chunk_bytes,
         maximum_call_depth: hello.maximum_call_depth,
         maximum_causal_depth: hello.maximum_causal_depth
     }}
  end

  defp handle_envelope(
         %{phase: {:host_ready, correlation_id}} = state,
         %{payload: {:ready, _}, trace: %{correlation_id: correlation_id}} = envelope
       ) do
    {:ok, _} = Sender.send(state.sender, {:ready, %Oll.Protocol.SessionReady{}}, envelope.trace)
    {:continue, %{state | phase: :active}}
  end

  defp handle_envelope(%{phase: :active} = state, %{payload: {:start_job, request}} = envelope) do
    job_id = request.job_id && request.job_id.value

    invocation =
      case request.invocation do
        {:action, action} -> action
        _ -> nil
      end

    with true <- is_binary(job_id) and Regex.match?(@uuid_v4, job_id),
         false <- Map.has_key?(state.jobs, job_id),
         %Oll.Protocol.ActionInvocation{} <- invocation,
         {_, _} = action <- Map.get(state.plugin.actions, invocation.action) do
      {:ok, _} =
        Sender.send(
          state.sender,
          {:job_accepted, %Oll.Protocol.JobAccepted{job_id: request.job_id}},
          envelope.trace,
          reply_to: envelope.message_id
        )

      reference = make_ref()
      owner = self()

      host = %Onelastleaf.PluginSDK.Host{
        owner: owner,
        sender: state.sender,
        maximum_artifact_chunk_bytes: state.maximum_artifact_chunk_bytes,
        maximum_call_depth: state.maximum_call_depth
      }

      task =
        start_job(
          action,
          request,
          invocation,
          envelope.message_id,
          envelope.trace,
          reference,
          host,
          state.sender,
          owner
        )

      jobs = Map.put(state.jobs, job_id, %{task: task, reference: reference})
      {:continue, %{state | jobs: jobs}}
    else
      _ -> protocol!("unsupported, unknown, or duplicate job invocation")
    end
  end

  defp handle_envelope(%{phase: :active} = state, %{payload: {:cancel_job, request}} = envelope) do
    job_id = request.job_id && request.job_id.value

    case Map.pop(state.jobs, job_id) do
      {nil, _} ->
        protocol!("cancellation names no active job")

      {%{task: task, reference: reference}, jobs} ->
        send(task.pid, {:oll_cancel, reference})
        Task.shutdown(task, 5_000) || Task.shutdown(task, :brutal_kill)

        acknowledgement = %Oll.Protocol.CancelJobAcknowledged{job_id: request.job_id}

        {:ok, _} =
          Sender.send(state.sender, {:cancel_job_acknowledged, acknowledgement}, envelope.trace,
            reply_to: envelope.message_id
          )

        {:continue, %{state | jobs: jobs}}
    end
  end

  defp handle_envelope(%{phase: :active} = state, %{payload: {:heartbeat, value}} = envelope) do
    {:ok, _} =
      Sender.send(state.sender, {:heartbeat, value}, envelope.trace,
        reply_to: envelope.message_id
      )

    {:continue, state}
  end

  defp handle_envelope(%{phase: :active} = state, %{payload: {:shutdown, _}} = envelope) do
    cancel_all(state.jobs)

    {:ok, _} =
      Sender.send(
        state.sender,
        {:shutdown_acknowledged, %Oll.Protocol.ShutdownAcknowledged{}},
        envelope.trace,
        reply_to: envelope.message_id
      )

    {:stop, %{state | jobs: %{}, phase: :closed}}
  end

  defp handle_envelope(_state, %{payload: {:protocol_error, error}}) do
    raise "host protocol error: #{error.message}"
  end

  defp handle_envelope(_state, _envelope), do: protocol!("unexpected host message")

  defp start_job(
         {_description, handler},
         request,
         invocation,
         parent_call_id,
         trace,
         reference,
         host,
         sender,
         owner
       ) do
    Task.async(fn ->
      context = %ActionContext{
        job_id: request.job_id.value,
        deadline: request.deadline,
        trace: trace,
        cancellation: reference,
        host: host,
        parent_call_id: parent_call_id
      }

      update =
        try do
          case handler.(context, invocation.arguments) do
            %ActionResult{} = result ->
              ActionContext.check_cancellation!(context)

              %Oll.Protocol.JobUpdate{
                job_id: request.job_id,
                state: :JOB_STATE_SUCCEEDED,
                progress: 1.0,
                result: result.value,
                artifacts: result.artifacts
              }

            other ->
              raise "action returned #{inspect(other)} instead of ActionResult"
          end
        rescue
          Onelastleaf.PluginSDK.CancelledError ->
            :cancelled

          error ->
            %Oll.Protocol.JobUpdate{
              job_id: request.job_id,
              state: :JOB_STATE_FAILED,
              progress: 1.0,
              error: %Oll.Protocol.ProtocolError{
                code: :ERROR_CODE_INTERNAL,
                message: Exception.message(error)
              }
            }
        end

      if update != :cancelled, do: Sender.send(sender, {:job_update, update}, trace)
      send(owner, {:job_finished, request.job_id.value})
    end)
  end

  defp cancel_all(jobs) do
    Enum.each(jobs, fn {_id, %{task: task, reference: reference}} ->
      send(task.pid, {:oll_cancel, reference})
      Task.shutdown(task, 5_000) || Task.shutdown(task, :brutal_kill)
    end)
  end

  defp validate_envelope!(state, envelope) do
    if byte_size(Protobuf.encode(envelope)) > @maximum_envelope_bytes,
      do: protocol!("host envelope exceeds 64 MiB")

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
      hello.node != nil and hello.protocol_schema_sha256 == @fingerprint and
        hello.plugin_id != nil and
        hello.plugin_id.value == plugin_id and hello.plugin_name != nil and
        hello.plugin_name.value != "" and
        hello.maximum_call_depth > 0 and hello.maximum_causal_depth > 0 and
        hello.maximum_artifact_chunk_bytes > 0

    unless valid, do: protocol!("HostHello does not describe the expected plugin instance")
  end

  defp parse_endpoint!(value) do
    uri = URI.parse(value)

    valid_host =
      uri.host == "::1" or
        case :inet.parse_ipv4_address(to_charlist(uri.host || "")) do
          {:ok, {127, _, _, _}} -> true
          _ -> false
        end

    unless uri.scheme == "http" and is_integer(uri.port) and uri.port in 1..65_535 and
             valid_host and uri.userinfo == nil and uri.query == nil and uri.fragment == nil and
             uri.path in [nil, ""] do
      raise "OLL_PLUGIN_ENDPOINT must be an explicit plaintext loopback HTTP endpoint"
    end

    %{host: uri.host, port: uri.port, target: value}
  end

  defp remove_pending(state, message_id) do
    case Map.pop(state.pending, message_id) do
      {nil, _} ->
        state

      {{_pid, _correlation_id, monitor}, pending} ->
        Process.demonitor(monitor, [:flush])
        %{state | pending: pending, pending_refs: Map.delete(state.pending_refs, monitor)}
    end
  end

  defp protocol!(message), do: raise("plugin protocol violation: #{message}")
end
