defmodule Onelastleaf.PluginSDK.Transport do
  @moduledoc false

  @callback send(term(), Oll.Protocol.PluginEnvelope.t()) ::
              {:ok, term()} | {:error, term()}
  @callback close(term()) :: {:ok, term()} | {:error, term()}
end

defmodule Onelastleaf.PluginSDK.Transport.GRPC do
  @moduledoc false
  @behaviour Onelastleaf.PluginSDK.Transport

  @impl true
  def send(stream, envelope) do
    {:ok, GRPC.Stub.send_request(stream, envelope)}
  rescue
    error -> {:error, error}
  catch
    kind, reason -> {:error, {kind, reason}}
  end

  @impl true
  def close(stream) do
    {:ok, GRPC.Stub.end_stream(stream)}
  rescue
    error -> {:error, error}
  catch
    kind, reason -> {:error, {kind, reason}}
  end
end
