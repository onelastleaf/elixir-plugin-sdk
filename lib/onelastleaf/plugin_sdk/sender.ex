defmodule Onelastleaf.PluginSDK.Sender do
  @moduledoc false
  use GenServer

  @maximum_envelope_bytes 64 * 1024 * 1024

  def start_link(stream), do: GenServer.start_link(__MODULE__, stream)

  def configure(pid, session_id, instance_id) do
    GenServer.call(pid, {:configure, session_id, instance_id})
  end

  def send(pid, payload, trace, options \\ []) do
    GenServer.call(pid, {:send, payload, trace, options}, :infinity)
  end

  def send_request(pid, payload, trace, owner) do
    GenServer.call(pid, {:send_request, payload, trace, owner}, :infinity)
  end

  @impl true
  def init(stream) do
    {:ok, %{stream: stream, session_id: "", instance_id: "", next_id: 1}}
  end

  @impl true
  def handle_call({:configure, session_id, instance_id}, _from, state) do
    {:reply, :ok, %{state | session_id: session_id, instance_id: instance_id}}
  end

  def handle_call({:send, payload, trace, options}, _from, state) do
    case take_message_id(state) do
      {:ok, message_id, state} ->
        {reply, state} = transmit(state, message_id, payload, trace, options)
        {:reply, reply, state}

      {:error, reason} ->
        {:reply, {:error, reason}, state}
    end
  end

  def handle_call({:send_request, payload, trace, owner}, {caller, _tag}, state) do
    case take_message_id(state) do
      {:ok, message_id, state} ->
        registration = make_ref()

        send(
          owner,
          {:register_pending, message_id, caller, trace.correlation_id, self(), registration}
        )

        receive do
          {:pending_registered, ^registration, ^message_id} -> :ok
        end

        {reply, state} = transmit(state, message_id, payload, trace, [])
        if match?({:error, _}, reply), do: send(owner, {:unregister_pending, message_id})
        {:reply, reply, state}

      {:error, reason} ->
        {:reply, {:error, reason}, state}
    end
  end

  defp take_message_id(%{next_id: next_id} = state)
       when next_id < 18_446_744_073_709_551_615 do
    {:ok, next_id, %{state | next_id: next_id + 1}}
  end

  defp take_message_id(_state), do: {:error, :message_ids_exhausted}

  defp transmit(state, message_id, payload, trace, options) do
    envelope = %Oll.Protocol.PluginEnvelope{
      message_id: message_id,
      reply_to: Keyword.get(options, :reply_to),
      session_id: state.session_id,
      plugin_instance_id: state.instance_id,
      trace: trace,
      payload: payload
    }

    if byte_size(Protobuf.encode(envelope)) > @maximum_envelope_bytes do
      {{:error, :payload_too_large}, state}
    else
      stream =
        GRPC.Stub.send_request(state.stream, envelope,
          max_message_length: @maximum_envelope_bytes
        )

      {{:ok, message_id}, %{state | stream: stream}}
    end
  end
end
