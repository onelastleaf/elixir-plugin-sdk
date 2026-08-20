defmodule Onelastleaf.PluginSDK.Host do
  @moduledoc false

  alias Onelastleaf.PluginSDK.{Cancellation, CancelledError, Protocol, Sender}

  @enforce_keys [
    :sender,
    :maximum_artifact_chunk_bytes,
    :maximum_call_depth,
    :cancellation
  ]
  defstruct [
    :sender,
    :maximum_artifact_chunk_bytes,
    :maximum_call_depth,
    :cancellation,
    :deadline
  ]

  @type t :: %__MODULE__{
          sender: Sender.t(),
          maximum_artifact_chunk_bytes: pos_integer(),
          maximum_call_depth: pos_integer(),
          cancellation: Cancellation.t(),
          deadline: Google.Protobuf.Timestamp.t() | nil
        }

  def call(%__MODULE__{} = host, call, %Oll.Protocol.TraceContext{} = trace) do
    Cancellation.check!(host.cancellation)
    request = %Oll.Protocol.HostCallRequest{call: call}

    case request(host, {:host_call, request}, trace) do
      {:host_result, %{result: {:error, error}}} ->
        {:error, {:host, error}}

      {:host_result, response} ->
        {:ok, response}

      {:protocol_error, error} ->
        {:error, {:host, error}}

      _ ->
        {:error, :unexpected_host_response}
    end
  end

  def get_config(host, path, trace) do
    case call(host, {:get_config, %Oll.Protocol.GetConfigRequest{path: path}}, trace) do
      {:ok, %{result: {:get_config, response}}} -> {:ok, response}
      {:ok, _other} -> {:error, :unexpected_host_response}
      error -> error
    end
  end

  def invoke_config_function(host, function, arguments, trace) do
    request = %Oll.Protocol.InvokeConfigFunctionRequest{
      function: function,
      arguments: arguments
    }

    case call(host, {:invoke_config_function, request}, trace) do
      {:ok, %{result: {:invoke_config_function, response}}} -> {:ok, response}
      {:ok, _other} -> {:error, :unexpected_host_response}
      error -> error
    end
  end

  def log(host, level, target, message, fields, trace) do
    Cancellation.check!(host.cancellation)

    unless Protocol.valid_log_level?(level) and is_binary(target) and target != "" and
             String.valid?(target) and is_binary(message) and String.valid?(message) do
      raise ArgumentError, "log level, target, or message is invalid"
    end

    case Protocol.validate_log_fields(fields) do
      :ok -> :ok
      {:error, reason} -> raise ArgumentError, "log fields are invalid: #{reason}"
    end

    now = System.system_time(:nanosecond)

    record = %Oll.Protocol.LogRecord{
      timestamp: %Google.Protobuf.Timestamp{
        seconds: div(now, 1_000_000_000),
        nanos: rem(now, 1_000_000_000)
      },
      level: level,
      target: target,
      message: message,
      fields: fields
    }

    case Sender.send(host.sender, {:log, record}, trace, scope: host.cancellation) do
      {:ok, _message_id} -> :ok
      error -> error
    end
  end

  @doc false
  def request(%__MODULE__{} = host, payload, trace) do
    Cancellation.check!(host.cancellation)

    case Sender.send_request(host.sender, payload, trace, host.cancellation) do
      {:ok, message_id} -> wait_for_response(host, message_id)
      {:error, :job_finished} -> raise CancelledError
      {:error, reason} -> raise "could not send host request: #{inspect(reason)}"
    end
  end

  defp wait_for_response(host, message_id) do
    case host.deadline do
      nil -> wait_without_deadline(host, message_id)
      %Google.Protobuf.Timestamp{} -> wait_with_deadline(host, message_id)
    end
  end

  defp wait_without_deadline(host, message_id) do
    cancellation_reference = host.cancellation.reference

    receive do
      {:oll_host_response, ^message_id, response} ->
        response

      {:oll_cancel, ^cancellation_reference} ->
        cancel_pending_request(host, message_id)
    end
  end

  defp wait_with_deadline(host, message_id) do
    cancellation_reference = host.cancellation.reference
    remaining = Protocol.milliseconds_until!(host.deadline)

    receive do
      {:oll_host_response, ^message_id, response} ->
        response

      {:oll_cancel, ^cancellation_reference} ->
        cancel_pending_request(host, message_id)
    after
      Protocol.timer_delay(remaining) ->
        if Protocol.milliseconds_until!(host.deadline) == 0 do
          cancel_pending_request(host, message_id)
        else
          wait_with_deadline(host, message_id)
        end
    end
  end

  defp cancel_pending_request(host, message_id) do
    Cancellation.cancel(host.cancellation)
    :ok = Sender.cancel_request(host.sender, message_id)
    raise CancelledError
  end
end
