defmodule Oll.Protocol.ConfigFunctionRef do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ConfigFunctionRef",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :session_id, 1, type: :string, json_name: "sessionId"
  field :function_id, 2, type: :string, json_name: "functionId"
end

defmodule Oll.Protocol.ConfigList do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ConfigList",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :values, 1, repeated: true, type: Oll.Protocol.ConfigValue
end

defmodule Oll.Protocol.ConfigMap.EntriesEntry do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ConfigMap.EntriesEntry",
    map: true,
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :key, 1, type: :string
  field :value, 2, type: Oll.Protocol.ConfigValue
end

defmodule Oll.Protocol.ConfigMap do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ConfigMap",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :entries, 1, repeated: true, type: Oll.Protocol.ConfigMap.EntriesEntry, map: true
end

defmodule Oll.Protocol.ConfigValue do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ConfigValue",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  oneof :kind, 0

  field :null_value, 1,
    type: Google.Protobuf.NullValue,
    json_name: "nullValue",
    enum: true,
    oneof: 0

  field :bool_value, 2, type: :bool, json_name: "boolValue", oneof: 0
  field :integer_value, 3, type: :sint64, json_name: "integerValue", oneof: 0
  field :number_value, 4, type: :double, json_name: "numberValue", oneof: 0
  field :string_value, 5, type: :string, json_name: "stringValue", oneof: 0
  field :bytes_value, 6, type: :bytes, json_name: "bytesValue", oneof: 0
  field :list_value, 7, type: Oll.Protocol.ConfigList, json_name: "listValue", oneof: 0
  field :map_value, 8, type: Oll.Protocol.ConfigMap, json_name: "mapValue", oneof: 0

  field :function_value, 9,
    type: Oll.Protocol.ConfigFunctionRef,
    json_name: "functionValue",
    oneof: 0

  field :timestamp_value, 10,
    type: Google.Protobuf.Timestamp,
    json_name: "timestampValue",
    oneof: 0

  field :duration_value, 11, type: Google.Protobuf.Duration, json_name: "durationValue", oneof: 0
end

defmodule Oll.Protocol.ConfigPathSegment do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ConfigPathSegment",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  oneof :kind, 0

  field :key, 1, type: :string, oneof: 0
  field :index, 2, type: :uint64, oneof: 0
end

defmodule Oll.Protocol.ConfigPath do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ConfigPath",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :segments, 1, repeated: true, type: Oll.Protocol.ConfigPathSegment
end

defmodule Oll.Protocol.GetConfigRequest do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.GetConfigRequest",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :path, 1, type: Oll.Protocol.ConfigPath
end

defmodule Oll.Protocol.GetConfigResponse do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.GetConfigResponse",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :value, 1, type: Oll.Protocol.ConfigValue
end

defmodule Oll.Protocol.InvokeConfigFunctionRequest do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.InvokeConfigFunctionRequest",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :function, 1, type: Oll.Protocol.ConfigFunctionRef
  field :arguments, 2, repeated: true, type: Oll.Protocol.ConfigValue
end

defmodule Oll.Protocol.InvokeConfigFunctionResponse do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.InvokeConfigFunctionResponse",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :results, 1, repeated: true, type: Oll.Protocol.ConfigValue
end
