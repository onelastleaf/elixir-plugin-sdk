defmodule Onelastleaf.PluginSDK.SDKCase do
  @moduledoc false
  use ExUnit.CaseTemplate

  alias Onelastleaf.PluginSDK.{Sender, TestTransport}

  using do
    quote do
      import Onelastleaf.PluginSDK.SDKCase
    end
  end

  def start_sender(_context, options \\ []) do
    {:ok, transport} = TestTransport.start_link(self())
    {:ok, sender} = Sender.start(transport, [transport: TestTransport] ++ options)
    :ok = Sender.configure(sender, "session", "instance")

    ExUnit.Callbacks.on_exit(fn ->
      Sender.stop(sender)
      if Process.alive?(transport), do: Agent.stop(transport)
    end)

    {sender, transport}
  end

  def trace(correlation_id \\ "00000000-0000-4000-8000-000000000001") do
    %Oll.Protocol.TraceContext{
      correlation_id: correlation_id,
      call_depth: 0,
      causal_depth: 0
    }
  end

  def response(request, payload) do
    %Oll.Protocol.PluginEnvelope{
      message_id: 1,
      reply_to: request.message_id,
      session_id: request.session_id,
      plugin_instance_id: request.plugin_instance_id,
      trace: request.trace,
      payload: payload
    }
  end

  def uuid(suffix) when suffix in 0..9 do
    "00000000-0000-4000-8000-00000000000#{suffix}"
  end
end
