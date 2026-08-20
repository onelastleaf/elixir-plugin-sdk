defmodule Onelastleaf.PluginSDK.TestTransport do
  @moduledoc false
  @behaviour Onelastleaf.PluginSDK.Transport

  def start_link(owner) do
    Agent.start_link(fn -> %{owner: owner, directives: :queue.new()} end)
  end

  def fail_next(transport, reason) do
    enqueue(transport, {:error, reason})
  end

  def block_next(transport) do
    reference = make_ref()
    enqueue(transport, {:block, reference})
    reference
  end

  @impl true
  def send(transport, envelope) do
    {owner, directive} =
      Agent.get_and_update(transport, fn state ->
        case :queue.out(state.directives) do
          {{:value, directive}, directives} ->
            {{state.owner, directive}, %{state | directives: directives}}

          {:empty, _directives} ->
            {{state.owner, :ok}, state}
        end
      end)

    Kernel.send(owner, {:transport_send, envelope, directive})

    case directive do
      :ok ->
        {:ok, transport}

      {:error, reason} ->
        {:error, reason}

      {:block, reference} ->
        Kernel.send(owner, {:transport_blocked, self(), reference})

        receive do
          {:release_transport, ^reference} -> {:ok, transport}
        end
    end
  end

  @impl true
  def close(transport) do
    owner = Agent.get(transport, & &1.owner)
    Kernel.send(owner, :transport_closed)
    {:ok, transport}
  end

  defp enqueue(transport, directive) do
    Agent.update(transport, fn state ->
      %{state | directives: :queue.in(directive, state.directives)}
    end)
  end
end
