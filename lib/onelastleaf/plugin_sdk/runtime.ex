defmodule Onelastleaf.PluginSDK.Runtime do
  @moduledoc false

  alias Onelastleaf.PluginSDK.{Sender, Session}

  def run!(plugin) do
    endpoint = System.fetch_env!("OLL_PLUGIN_ENDPOINT") |> parse_endpoint!()

    {:ok, channel} =
      GRPC.Stub.connect(endpoint,
        adapter: GRPC.Client.Adapters.Mint,
        adapter_opts: [protocols: [:http2]]
      )

    try do
      stream = Oll.Protocol.PluginRuntime.Stub.connect(channel, timeout: :infinity)
      run_stream(plugin, stream)
    after
      GRPC.Stub.disconnect(channel)
    end
  end

  defp run_stream(plugin, stream) do
    {:ok, sender} = Sender.start(stream)

    try do
      {:ok, job_supervisor} = Task.Supervisor.start_link()

      outcome =
        try do
          state = Session.new_state(plugin, sender, job_supervisor)
          run_session_tasks(state, stream)
        after
          stop_job_supervisor(job_supervisor)
        end

      if outcome == :graceful_shutdown, do: safe_close_sender(sender)
      :ok
    after
      Sender.stop(sender)
    end
  end

  defp run_session_tasks(state, stream) do
    owner = self()
    {:ok, receiver} = Task.start_link(fn -> receive_stream(stream, owner) end)

    try do
      {:ok, liveness} =
        Task.start_link(fn ->
          IO.binread(:stdio, :eof)
          send(owner, :parent_eof)
        end)

      try do
        loop(state)
      after
        stop_task(liveness)
      end
    after
      stop_task(receiver)
    end
  end

  defp loop(state) do
    receive do
      {:receiver_event, receiver, reference, event} ->
        case Session.dispatch(state, event) do
          {:continue, state} ->
            send(receiver, {:receiver_continue, reference})
            loop(state)

          {:stop, _state} ->
            send(receiver, {:receiver_stop, reference})
            :graceful_shutdown
        end

      :parent_eof ->
        :parent_eof

      {:host_stream_error, error} ->
        raise "host stream failed: #{inspect(error)}"

      :host_stream_closed ->
        raise "host closed the plugin stream"

      event ->
        case Session.dispatch(state, event) do
          {:continue, state} -> loop(state)
          {:stop, _state} -> :graceful_shutdown
        end
    end
  end

  defp receive_stream(stream, owner) do
    case GRPC.Stub.recv(stream, timeout: :infinity) do
      {:ok, enumerable} ->
        Enum.reduce_while(enumerable, :ok, fn
          {:ok, envelope}, :ok ->
            deliver_receiver_event(owner, {:host_envelope, envelope})

          {:error, error}, :ok ->
            send(owner, {:host_stream_error, error})
            {:halt, :ok}
        end)

      {:error, error} ->
        send(owner, {:host_stream_error, error})
    end

    send(owner, :host_stream_closed)
  rescue
    error -> send(owner, {:host_stream_error, error})
  catch
    kind, reason -> send(owner, {:host_stream_error, {kind, reason}})
  end

  defp deliver_receiver_event(owner, event) do
    reference = make_ref()
    send(owner, {:receiver_event, self(), reference, event})

    receive do
      {:receiver_continue, ^reference} -> {:cont, :ok}
      {:receiver_stop, ^reference} -> {:halt, :ok}
    end
  end

  defp parse_endpoint!(value) do
    uri = URI.parse(value)

    valid_host =
      uri.host == "::1" or
        case :inet.parse_ipv4_address(to_charlist(uri.host || "")) do
          {:ok, {127, _, _, _}} -> true
          _other -> false
        end

    unless uri.scheme == "http" and is_integer(uri.port) and uri.port in 1..65_535 and
             valid_host and uri.userinfo == nil and uri.query == nil and uri.fragment == nil and
             uri.path in [nil, ""] do
      raise "OLL_PLUGIN_ENDPOINT must be an explicit plaintext loopback HTTP endpoint"
    end

    value
  end

  defp safe_close_sender(sender) do
    Sender.close(sender)
    :ok
  catch
    _kind, _reason -> :ok
  end

  defp stop_job_supervisor(supervisor) do
    if Process.alive?(supervisor) do
      supervisor
      |> Task.Supervisor.children()
      |> Enum.each(&Process.exit(&1, :kill))

      Supervisor.stop(supervisor, :normal, 5_000)
    end

    :ok
  catch
    :exit, _reason -> :ok
  end

  defp stop_task(pid) do
    Process.unlink(pid)
    if Process.alive?(pid), do: Process.exit(pid, :kill)
    :ok
  end
end
