defmodule Onelastleaf.PluginSDK.Protocol do
  @moduledoc false

  @maximum_uint64 18_446_744_073_709_551_615
  @maximum_queued_sends 256
  @cancellation_grace_ms 5_000
  # OTP releases compatible with Elixir 1.16 all accept the historical uint32
  # timer range. Longer absolute deadlines are revisited in safe-sized slices.
  @maximum_timer_delay_ms 4_294_967_295
  @timestamp_min_seconds -62_135_596_800
  @timestamp_max_seconds 253_402_300_799
  @duration_max_seconds 315_576_000_000
  @maximum_config_value_depth 33
  @minimum_int64 -9_223_372_036_854_775_808
  @maximum_int64 9_223_372_036_854_775_807
  @maximum_finite_float 1.7976931348623157e308

  @plugin_id ~r/^(?=.{3,191}$)[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+$/
  @uuid_v4 ~r/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/
  @dns_label ~r/^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/

  def maximum_uint64, do: @maximum_uint64
  def maximum_message_id, do: @maximum_uint64
  def maximum_queued_sends, do: @maximum_queued_sends
  def cancellation_grace_ms, do: @cancellation_grace_ms
  def timer_delay(milliseconds), do: min(milliseconds, @maximum_timer_delay_ms)

  def valid_plugin_id?(value), do: is_binary(value) and Regex.match?(@plugin_id, value)
  def valid_uuid_v4?(value), do: is_binary(value) and Regex.match?(@uuid_v4, value)
  def valid_node_name?(value), do: valid_dns_label?(value)
  def valid_plugin_name?(value), do: valid_dns_label?(value)

  def valid_optional_timestamp?(nil), do: true
  def valid_optional_timestamp?(timestamp), do: valid_timestamp?(timestamp)

  def valid_timestamp?(%Google.Protobuf.Timestamp{seconds: seconds, nanos: nanos}) do
    seconds in @timestamp_min_seconds..@timestamp_max_seconds and nanos in 0..999_999_999
  end

  def valid_timestamp?(_timestamp), do: false

  def valid_duration?(%Google.Protobuf.Duration{seconds: seconds, nanos: nanos}) do
    seconds in -@duration_max_seconds..@duration_max_seconds and
      nanos in -999_999_999..999_999_999 and
      not (seconds > 0 and nanos < 0) and
      not (seconds < 0 and nanos > 0)
  end

  def valid_duration?(_duration), do: false

  def milliseconds_until!(%Google.Protobuf.Timestamp{} = timestamp) do
    unless valid_timestamp?(timestamp), do: raise(ArgumentError, "invalid protobuf timestamp")

    deadline = timestamp.seconds * 1_000 + div(timestamp.nanos, 1_000_000)
    max(deadline - System.system_time(:millisecond), 0)
  end

  def validate_serializable_config_value(%Oll.Protocol.ConfigValue{} = value) do
    with :ok <- validate_config_value(value, 0) do
      _encoded = Protobuf.encode_to_iodata(value)
      :ok
    end
  rescue
    _error -> {:error, "value cannot be encoded as ConfigValue"}
  catch
    _kind, _reason -> {:error, "value cannot be encoded as ConfigValue"}
  end

  def validate_serializable_config_value(_value),
    do: {:error, "value must be a ConfigValue"}

  def validate_log_fields(fields) when is_map(fields), do: validate_config_entries(fields, 0)
  def validate_log_fields(_fields), do: {:error, "log fields must be a map"}

  def valid_log_level?(level) do
    level in [
      :LOG_LEVEL_TRACE,
      :LOG_LEVEL_DEBUG,
      :LOG_LEVEL_INFO,
      :LOG_LEVEL_WARN,
      :LOG_LEVEL_ERROR
    ]
  end

  defp validate_config_value(_value, depth) when depth > @maximum_config_value_depth,
    do: {:error, "nesting exceeds the supported depth"}

  defp validate_config_value(%Oll.Protocol.ConfigValue{kind: kind}, depth) do
    case kind do
      {:null_value, value} when value in [:NULL_VALUE, 0] ->
        :ok

      {:bool_value, value} when is_boolean(value) ->
        :ok

      {:integer_value, value} when value in @minimum_int64..@maximum_int64 ->
        :ok

      {:number_value, value}
      when is_float(value) and value == value and value >= -@maximum_finite_float and
             value <= @maximum_finite_float ->
        :ok

      {:string_value, value} when is_binary(value) ->
        if String.valid?(value), do: :ok, else: {:error, "strings must be valid UTF-8"}

      {:bytes_value, value} when is_binary(value) ->
        :ok

      {:list_value, %Oll.Protocol.ConfigList{values: values}} when is_list(values) ->
        validate_config_values(values, depth + 1)

      {:map_value, %Oll.Protocol.ConfigMap{entries: entries}} when is_map(entries) ->
        validate_config_entries(entries, depth + 1)

      {:function_value, %Oll.Protocol.ConfigFunctionRef{}} ->
        {:error, "session-scoped functions cannot be stored in an action result"}

      {:timestamp_value, timestamp} ->
        if valid_timestamp?(timestamp),
          do: :ok,
          else: {:error, "timestamp is outside the protobuf domain"}

      {:duration_value, duration} ->
        if valid_duration?(duration),
          do: :ok,
          else: {:error, "duration is outside the protobuf domain"}

      nil ->
        {:error, "kind is required"}

      _other ->
        {:error, "kind contains an invalid value"}
    end
  end

  defp validate_config_values(values, depth) do
    Enum.reduce_while(values, :ok, fn value, :ok ->
      case validate_config_value(value, depth) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp validate_config_entries(entries, depth) do
    Enum.reduce_while(entries, :ok, fn
      {key, value}, :ok when is_binary(key) ->
        if String.valid?(key) do
          case validate_config_value(value, depth) do
            :ok -> {:cont, :ok}
            error -> {:halt, error}
          end
        else
          {:halt, {:error, "map keys must be valid UTF-8"}}
        end

      _entry, :ok ->
        {:halt, {:error, "map keys must be strings"}}
    end)
  end

  defp valid_dns_label?(value), do: is_binary(value) and Regex.match?(@dns_label, value)
end
