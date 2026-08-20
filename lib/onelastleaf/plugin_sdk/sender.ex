defmodule Onelastleaf.PluginSDK.Sender do
  @moduledoc false
  use GenServer

  alias Onelastleaf.PluginSDK.{Cancellation, Protocol}

  @control_timeout_ms 250

  @enforce_keys [:pid, :admission]
  defstruct [:pid, :admission]

  @type t :: %__MODULE__{pid: pid(), admission: :atomics.atomics_ref()}

  def start(stream, options \\ []) do
    transport = Keyword.get(options, :transport, Onelastleaf.PluginSDK.Transport.GRPC)
    admission = :atomics.new(1, signed: false)

    case GenServer.start(__MODULE__, {stream, transport}) do
      {:ok, pid} -> {:ok, %__MODULE__{pid: pid, admission: admission}}
      error -> error
    end
  end

  def stop(%__MODULE__{pid: pid}) do
    if Process.alive?(pid) do
      try do
        GenServer.stop(pid, :normal, @control_timeout_ms)
      catch
        :exit, _reason -> kill(pid)
      end
    end

    :ok
  end

  def close(%__MODULE__{} = sender, timeout \\ 1_000) do
    GenServer.call(sender.pid, :close, timeout)
  end

  def configure(%__MODULE__{} = sender, session_id, instance_id) do
    GenServer.call(sender.pid, {:configure, session_id, instance_id})
  end

  def send(%__MODULE__{} = sender, payload, trace, options \\ []) do
    admitted_call(sender, {:send, payload, trace, options})
  end

  # Session control messages must not be rejected merely because action output
  # has filled its admission budget. They still pass through the same GenServer
  # and therefore preserve the single ordered wire sequence.
  def send_control(%__MODULE__{} = sender, payload, trace, options \\ []) do
    control_call(sender.pid, {:send, payload, trace, options})
  end

  def send_request(%__MODULE__{} = sender, payload, trace, scope \\ nil) do
    admitted_call(sender, {:send_request, payload, trace, self(), scope})
  end

  def cancel_request(%__MODULE__{} = sender, message_id) do
    GenServer.call(sender.pid, {:cancel_request, message_id})
  end

  def close_scope(%__MODULE__{} = sender, %Cancellation{} = cancellation, job_pid \\ nil) do
    :ok = Cancellation.cancel(cancellation, job_pid)
    control_call(sender.pid, {:close_scope, cancellation.reference})
  end

  def deliver_response(%__MODULE__{} = sender, envelope) do
    GenServer.call(sender.pid, {:deliver_response, envelope})
  end

  @impl true
  def init({stream, transport}) do
    {:ok,
     %{
       stream: stream,
       transport: transport,
       session_id: "",
       instance_id: "",
       next_id: 1,
       pending: %{},
       pending_refs: %{}
     }}
  end

  @impl true
  def handle_call(:close, _from, state) do
    case state.transport.close(state.stream) do
      {:ok, stream} -> {:reply, :ok, %{state | stream: stream}}
      {:error, reason} -> {:reply, {:error, reason}, state}
    end
  end

  def handle_call({:configure, session_id, instance_id}, _from, state) do
    {:reply, :ok, %{state | session_id: session_id, instance_id: instance_id}}
  end

  def handle_call({:send, payload, trace, options}, _from, state) do
    if scope_open?(Keyword.get(options, :scope)) do
      case take_message_id(state) do
        {:ok, message_id, state} ->
          {reply, state} = transmit(state, message_id, payload, trace, options)
          {:reply, reply, state}

        {:error, reason} ->
          {:reply, {:error, reason}, state}
      end
    else
      {:reply, {:error, :job_finished}, state}
    end
  end

  def handle_call({:send_request, payload, trace, caller, scope}, _from, state) do
    if scope_open?(scope) do
      case take_message_id(state) do
        {:ok, message_id, state} ->
          monitor = Process.monitor(caller)

          pending =
            Map.put(state.pending, message_id, %{
              pid: caller,
              monitor: monitor,
              trace: trace,
              scope_reference: scope_reference(scope)
            })

          state = %{
            state
            | pending: pending,
              pending_refs: Map.put(state.pending_refs, monitor, message_id)
          }

          case transmit(state, message_id, payload, trace, []) do
            {{:ok, ^message_id} = reply, state} ->
              {:reply, reply, state}

            {{:error, _reason} = error, state} ->
              {:reply, error, remove_pending(state, message_id)}
          end

        {:error, reason} ->
          {:reply, {:error, reason}, state}
      end
    else
      {:reply, {:error, :job_finished}, state}
    end
  end

  def handle_call({:cancel_request, message_id}, _from, state) do
    {:reply, :ok, remove_pending(state, message_id)}
  end

  def handle_call({:close_scope, scope_reference}, _from, state) do
    {:reply, :ok, cancel_pending_scope(state, scope_reference)}
  end

  def handle_call({:deliver_response, %{reply_to: reply_to} = envelope}, _from, state) do
    case Map.fetch(state.pending, reply_to) do
      :error ->
        # The requesting action may have completed or been cancelled while the
        # host operation was in flight. Such responses are harmless and cannot
        # be routed to another request because message IDs are never reused.
        {:reply, :stale, state}

      {:ok, pending} ->
        state = remove_pending(state, reply_to)

        if envelope.trace == pending.trace do
          send(pending.pid, {:oll_host_response, reply_to, envelope.payload})
          {:reply, :ok, state}
        else
          {:reply, {:error, :trace_mismatch}, state}
        end
    end
  end

  @impl true
  def handle_info({:DOWN, monitor, :process, _pid, _reason}, state) do
    case Map.fetch(state.pending_refs, monitor) do
      {:ok, message_id} -> {:noreply, remove_pending(state, message_id)}
      :error -> {:noreply, state}
    end
  end

  defp admitted_call(%__MODULE__{} = sender, request) do
    queued = :atomics.add_get(sender.admission, 1, 1)

    if queued > Protocol.maximum_queued_sends() do
      :atomics.sub(sender.admission, 1, 1)
      {:error, :output_queue_full}
    else
      try do
        GenServer.call(sender.pid, request, :infinity)
      after
        :atomics.sub(sender.admission, 1, 1)
      end
    end
  end

  defp take_message_id(%{next_id: next_id} = state) do
    if next_id <= Protocol.maximum_message_id() do
      {:ok, next_id, %{state | next_id: next_id + 1}}
    else
      {:error, :message_ids_exhausted}
    end
  end

  defp transmit(state, message_id, payload, trace, options) do
    envelope = %Oll.Protocol.PluginEnvelope{
      message_id: message_id,
      reply_to: Keyword.get(options, :reply_to),
      session_id: state.session_id,
      plugin_instance_id: state.instance_id,
      trace: trace,
      payload: payload
    }

    case state.transport.send(state.stream, envelope) do
      {:ok, stream} -> {{:ok, message_id}, %{state | stream: stream}}
      {:error, reason} -> {{:error, {:transport, reason}}, state}
    end
  end

  defp remove_pending(state, message_id) do
    case Map.pop(state.pending, message_id) do
      {nil, _pending} ->
        state

      {%{monitor: monitor}, pending} ->
        Process.demonitor(monitor, [:flush])
        %{state | pending: pending, pending_refs: Map.delete(state.pending_refs, monitor)}
    end
  end

  defp cancel_pending_scope(state, scope_reference) do
    state.pending
    |> Enum.filter(fn {_message_id, pending} ->
      pending.scope_reference == scope_reference
    end)
    |> Enum.reduce(state, fn {message_id, pending}, state ->
      send(pending.pid, {:oll_cancel, scope_reference})
      remove_pending(state, message_id)
    end)
  end

  defp scope_open?(nil), do: true
  defp scope_open?(%Cancellation{} = cancellation), do: not Cancellation.cancelled?(cancellation)

  defp scope_reference(nil), do: nil
  defp scope_reference(%Cancellation{reference: reference}), do: reference

  defp control_call(pid, request) do
    GenServer.call(pid, request, @control_timeout_ms)
  catch
    :exit, {:timeout, _call} -> {:error, :sender_unresponsive}
    :exit, reason -> {:error, {:sender_exit, reason}}
  end

  defp kill(pid) do
    monitor = Process.monitor(pid)
    Process.exit(pid, :kill)

    receive do
      {:DOWN, ^monitor, :process, ^pid, _reason} -> :ok
    after
      @control_timeout_ms -> :ok
    end
  end
end
