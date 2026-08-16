defmodule Oll.Protocol.LogLevel do
  @moduledoc false

  use Protobuf,
    enum: true,
    full_name: "oll.protocol.LogLevel",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :LOG_LEVEL_UNSPECIFIED, 0
  field :LOG_LEVEL_TRACE, 1
  field :LOG_LEVEL_DEBUG, 2
  field :LOG_LEVEL_INFO, 3
  field :LOG_LEVEL_WARN, 4
  field :LOG_LEVEL_ERROR, 5
end

defmodule Oll.Protocol.ErrorCode do
  @moduledoc false

  use Protobuf,
    enum: true,
    full_name: "oll.protocol.ErrorCode",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :ERROR_CODE_UNSPECIFIED, 0
  field :ERROR_CODE_INVALID_ARGUMENT, 1
  field :ERROR_CODE_NOT_FOUND, 2
  field :ERROR_CODE_ALREADY_EXISTS, 3
  field :ERROR_CODE_REVISION_CONFLICT, 4
  field :ERROR_CODE_CALL_DEPTH_EXCEEDED, 5
  field :ERROR_CODE_CAUSAL_DEPTH_EXCEEDED, 6
  field :ERROR_CODE_DEADLINE_EXCEEDED, 7
  field :ERROR_CODE_CANCELLED, 8
  field :ERROR_CODE_UNAVAILABLE, 9
  field :ERROR_CODE_PROTOCOL_MISMATCH, 10
  field :ERROR_CODE_FAILED_PRECONDITION, 11
  field :ERROR_CODE_INTERNAL, 12
  field :ERROR_CODE_PAYLOAD_TOO_LARGE, 13
  field :ERROR_CODE_UNSUPPORTED, 14
end

defmodule Oll.Protocol.NodeId do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.NodeId",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :value, 1, type: :string
end

defmodule Oll.Protocol.NodeName do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.NodeName",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :value, 1, type: :string
end

defmodule Oll.Protocol.NodeIdentity do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.NodeIdentity",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :node_id, 1, type: Oll.Protocol.NodeId, json_name: "nodeId"
  field :node_name, 2, type: Oll.Protocol.NodeName, json_name: "nodeName"
end

defmodule Oll.Protocol.ReplicaId do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ReplicaId",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :value, 1, type: :string
end

defmodule Oll.Protocol.DocumentId do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.DocumentId",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :value, 1, type: :string
end

defmodule Oll.Protocol.CatalogNodeId do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CatalogNodeId",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :value, 1, type: :string
end

defmodule Oll.Protocol.BinaryId do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.BinaryId",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :value, 1, type: :string
end

defmodule Oll.Protocol.PluginId do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.PluginId",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :value, 1, type: :string
end

defmodule Oll.Protocol.PluginName do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.PluginName",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :value, 1, type: :string
end

defmodule Oll.Protocol.PluginJobId do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.PluginJobId",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :value, 1, type: :string
end

defmodule Oll.Protocol.PluginArtifactId do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.PluginArtifactId",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :value, 1, type: :string
end

defmodule Oll.Protocol.CatalogRevision do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CatalogRevision",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :token, 1, type: :bytes
end

defmodule Oll.Protocol.DocumentRevision do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.DocumentRevision",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :token, 1, type: :bytes
end

defmodule Oll.Protocol.TraceContext do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.TraceContext",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :correlation_id, 1, type: :string, json_name: "correlationId"
  field :parent_call_id, 2, proto3_optional: true, type: :uint64, json_name: "parentCallId"
  field :call_depth, 3, type: :uint32, json_name: "callDepth"
  field :causal_depth, 4, type: :uint32, json_name: "causalDepth"
  field :task_id, 5, proto3_optional: true, type: :string, json_name: "taskId"
  field :task_group_id, 6, proto3_optional: true, type: :string, json_name: "taskGroupId"
end

defmodule Oll.Protocol.ProtocolError.MetadataEntry do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ProtocolError.MetadataEntry",
    map: true,
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :key, 1, type: :string
  field :value, 2, type: :string
end

defmodule Oll.Protocol.ProtocolError do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ProtocolError",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :code, 1, type: Oll.Protocol.ErrorCode, enum: true
  field :message, 2, type: :string
  field :retryable, 3, type: :bool
  field :metadata, 4, repeated: true, type: Oll.Protocol.ProtocolError.MetadataEntry, map: true
  field :details, 5, repeated: true, type: Google.Protobuf.Any
end
