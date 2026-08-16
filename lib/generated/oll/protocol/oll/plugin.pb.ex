defmodule Oll.Protocol.JobState do
  @moduledoc false

  use Protobuf,
    enum: true,
    full_name: "oll.protocol.JobState",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :JOB_STATE_UNSPECIFIED, 0
  field :JOB_STATE_RUNNING, 1
  field :JOB_STATE_SUCCEEDED, 2
  field :JOB_STATE_FAILED, 3
end

defmodule Oll.Protocol.JobCancellationReason do
  @moduledoc false

  use Protobuf,
    enum: true,
    full_name: "oll.protocol.JobCancellationReason",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :JOB_CANCELLATION_REASON_UNSPECIFIED, 0
  field :JOB_CANCELLATION_REASON_USER_REQUEST, 1
  field :JOB_CANCELLATION_REASON_DEADLINE, 2
end

defmodule Oll.Protocol.HostHello do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.HostHello",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :node, 1, type: Oll.Protocol.NodeIdentity
  field :session_id, 2, type: :string, json_name: "sessionId"
  field :plugin_instance_id, 3, type: :string, json_name: "pluginInstanceId"
  field :protocol_schema_sha256, 4, type: :bytes, json_name: "protocolSchemaSha256"
  field :maximum_call_depth, 5, type: :uint32, json_name: "maximumCallDepth"
  field :maximum_causal_depth, 6, type: :uint32, json_name: "maximumCausalDepth"
  field :maximum_artifact_chunk_bytes, 7, type: :uint64, json_name: "maximumArtifactChunkBytes"
  field :plugin_id, 8, type: Oll.Protocol.PluginId, json_name: "pluginId"
  field :plugin_name, 9, type: Oll.Protocol.PluginName, json_name: "pluginName"
end

defmodule Oll.Protocol.ActionDescriptor do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ActionDescriptor",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :name, 1, type: :string
  field :description, 2, type: :string
end

defmodule Oll.Protocol.PluginHello do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.PluginHello",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :plugin_id, 1, type: Oll.Protocol.PluginId, json_name: "pluginId"
  field :plugin_name, 2, type: Oll.Protocol.PluginName, json_name: "pluginName"
  field :protocol_schema_sha256, 3, type: :bytes, json_name: "protocolSchemaSha256"
  field :actions, 4, repeated: true, type: Oll.Protocol.ActionDescriptor
  field :plugin_version, 5, type: :string, json_name: "pluginVersion"
end

defmodule Oll.Protocol.SessionReady do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.SessionReady",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3
end

defmodule Oll.Protocol.ActionInvocation do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ActionInvocation",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :action, 1, type: :string
  field :arguments, 2, repeated: true, type: :string
end

defmodule Oll.Protocol.StartJobRequest do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.StartJobRequest",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  oneof :invocation, 0

  field :job_id, 1, type: Oll.Protocol.PluginJobId, json_name: "jobId"
  field :deadline, 2, proto3_optional: true, type: Google.Protobuf.Timestamp
  field :action, 3, type: Oll.Protocol.ActionInvocation, oneof: 0
end

defmodule Oll.Protocol.JobAccepted do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.JobAccepted",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :job_id, 1, type: Oll.Protocol.PluginJobId, json_name: "jobId"
end

defmodule Oll.Protocol.JobUpdate do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.JobUpdate",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :job_id, 1, type: Oll.Protocol.PluginJobId, json_name: "jobId"
  field :state, 2, type: Oll.Protocol.JobState, enum: true
  field :progress, 3, proto3_optional: true, type: :double
  field :status_message, 4, proto3_optional: true, type: :string, json_name: "statusMessage"
  field :result, 5, proto3_optional: true, type: Oll.Protocol.ConfigValue
  field :error, 6, proto3_optional: true, type: Oll.Protocol.ProtocolError
  field :artifacts, 7, repeated: true, type: Oll.Protocol.ArtifactDescriptor
end

defmodule Oll.Protocol.ArtifactDescriptor do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ArtifactDescriptor",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :artifact_id, 1, type: Oll.Protocol.PluginArtifactId, json_name: "artifactId"
  field :file_name, 2, type: :string, json_name: "fileName"
  field :media_type, 3, type: :string, json_name: "mediaType"
  field :size_bytes, 4, type: :uint64, json_name: "sizeBytes"
  field :sha256, 5, type: :bytes
end

defmodule Oll.Protocol.ArtifactTransferStart do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ArtifactTransferStart",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :job_id, 1, type: Oll.Protocol.PluginJobId, json_name: "jobId"
  field :artifact, 2, type: Oll.Protocol.ArtifactDescriptor
  field :chunk_count, 3, type: :uint32, json_name: "chunkCount"
end

defmodule Oll.Protocol.ArtifactTransferAccepted do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ArtifactTransferAccepted",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :artifact_id, 1, type: Oll.Protocol.PluginArtifactId, json_name: "artifactId"
end

defmodule Oll.Protocol.ArtifactTransferChunk do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ArtifactTransferChunk",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :artifact_id, 1, type: Oll.Protocol.PluginArtifactId, json_name: "artifactId"
  field :chunk_index, 2, type: :uint32, json_name: "chunkIndex"
  field :data, 3, type: :bytes
end

defmodule Oll.Protocol.ArtifactTransferComplete do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ArtifactTransferComplete",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :artifact_id, 1, type: Oll.Protocol.PluginArtifactId, json_name: "artifactId"
end

defmodule Oll.Protocol.ArtifactStored do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ArtifactStored",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :artifact_id, 1, type: Oll.Protocol.PluginArtifactId, json_name: "artifactId"
end

defmodule Oll.Protocol.CancelJobRequest do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CancelJobRequest",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :job_id, 1, type: Oll.Protocol.PluginJobId, json_name: "jobId"
  field :reason, 2, type: Oll.Protocol.JobCancellationReason, enum: true
end

defmodule Oll.Protocol.CancelJobAcknowledged do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CancelJobAcknowledged",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :job_id, 1, type: Oll.Protocol.PluginJobId, json_name: "jobId"
end

defmodule Oll.Protocol.HostCallRequest do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.HostCallRequest",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  oneof :call, 0

  field :read_document, 1,
    type: Oll.Protocol.ReadDocumentRequest,
    json_name: "readDocument",
    oneof: 0

  field :list_directory, 2,
    type: Oll.Protocol.ListDirectoryRequest,
    json_name: "listDirectory",
    oneof: 0

  field :get_directory_tree, 3,
    type: Oll.Protocol.GetDirectoryTreeRequest,
    json_name: "getDirectoryTree",
    oneof: 0

  field :read_crdt, 4, type: Oll.Protocol.ReadCrdtRequest, json_name: "readCrdt", oneof: 0

  field :commit_documents, 5,
    type: Oll.Protocol.CommitDocumentsRequest,
    json_name: "commitDocuments",
    oneof: 0

  field :get_config, 6, type: Oll.Protocol.GetConfigRequest, json_name: "getConfig", oneof: 0

  field :invoke_config_function, 7,
    type: Oll.Protocol.InvokeConfigFunctionRequest,
    json_name: "invokeConfigFunction",
    oneof: 0
end

defmodule Oll.Protocol.HostCallResponse do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.HostCallResponse",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  oneof :result, 0

  field :read_document, 1,
    type: Oll.Protocol.ReadDocumentResponse,
    json_name: "readDocument",
    oneof: 0

  field :list_directory, 2,
    type: Oll.Protocol.ListDirectoryResponse,
    json_name: "listDirectory",
    oneof: 0

  field :get_directory_tree, 3,
    type: Oll.Protocol.GetDirectoryTreeResponse,
    json_name: "getDirectoryTree",
    oneof: 0

  field :read_crdt, 4, type: Oll.Protocol.ReadCrdtResponse, json_name: "readCrdt", oneof: 0

  field :commit_documents, 5,
    type: Oll.Protocol.CommitDocumentsResponse,
    json_name: "commitDocuments",
    oneof: 0

  field :get_config, 6, type: Oll.Protocol.GetConfigResponse, json_name: "getConfig", oneof: 0

  field :invoke_config_function, 7,
    type: Oll.Protocol.InvokeConfigFunctionResponse,
    json_name: "invokeConfigFunction",
    oneof: 0

  field :error, 15, type: Oll.Protocol.ProtocolError, oneof: 0
end

defmodule Oll.Protocol.LogRecord.FieldsEntry do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.LogRecord.FieldsEntry",
    map: true,
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :key, 1, type: :string
  field :value, 2, type: Oll.Protocol.ConfigValue
end

defmodule Oll.Protocol.LogRecord do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.LogRecord",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :timestamp, 1, type: Google.Protobuf.Timestamp
  field :level, 2, type: Oll.Protocol.LogLevel, enum: true
  field :target, 3, type: :string
  field :message, 4, type: :string
  field :fields, 5, repeated: true, type: Oll.Protocol.LogRecord.FieldsEntry, map: true
end

defmodule Oll.Protocol.Heartbeat do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.Heartbeat",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :nonce, 1, type: :uint64
end

defmodule Oll.Protocol.ShutdownRequest do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ShutdownRequest",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :reason, 1, type: :string

  field :grace_period_deadline, 2,
    type: Google.Protobuf.Timestamp,
    json_name: "gracePeriodDeadline"
end

defmodule Oll.Protocol.ShutdownAcknowledged do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ShutdownAcknowledged",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3
end

defmodule Oll.Protocol.PluginEnvelope do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.PluginEnvelope",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  oneof :payload, 0

  field :message_id, 1, type: :uint64, json_name: "messageId"
  field :reply_to, 2, proto3_optional: true, type: :uint64, json_name: "replyTo"
  field :session_id, 3, type: :string, json_name: "sessionId"
  field :plugin_instance_id, 4, type: :string, json_name: "pluginInstanceId"
  field :trace, 5, type: Oll.Protocol.TraceContext
  field :host_hello, 10, type: Oll.Protocol.HostHello, json_name: "hostHello", oneof: 0
  field :plugin_hello, 11, type: Oll.Protocol.PluginHello, json_name: "pluginHello", oneof: 0
  field :ready, 12, type: Oll.Protocol.SessionReady, oneof: 0
  field :start_job, 13, type: Oll.Protocol.StartJobRequest, json_name: "startJob", oneof: 0
  field :job_accepted, 14, type: Oll.Protocol.JobAccepted, json_name: "jobAccepted", oneof: 0
  field :job_update, 15, type: Oll.Protocol.JobUpdate, json_name: "jobUpdate", oneof: 0
  field :host_call, 16, type: Oll.Protocol.HostCallRequest, json_name: "hostCall", oneof: 0
  field :host_result, 17, type: Oll.Protocol.HostCallResponse, json_name: "hostResult", oneof: 0
  field :log, 18, type: Oll.Protocol.LogRecord, oneof: 0
  field :heartbeat, 19, type: Oll.Protocol.Heartbeat, oneof: 0
  field :shutdown, 20, type: Oll.Protocol.ShutdownRequest, oneof: 0

  field :shutdown_acknowledged, 21,
    type: Oll.Protocol.ShutdownAcknowledged,
    json_name: "shutdownAcknowledged",
    oneof: 0

  field :protocol_error, 22,
    type: Oll.Protocol.ProtocolError,
    json_name: "protocolError",
    oneof: 0

  field :artifact_start, 23,
    type: Oll.Protocol.ArtifactTransferStart,
    json_name: "artifactStart",
    oneof: 0

  field :artifact_accepted, 24,
    type: Oll.Protocol.ArtifactTransferAccepted,
    json_name: "artifactAccepted",
    oneof: 0

  field :artifact_chunk, 25,
    type: Oll.Protocol.ArtifactTransferChunk,
    json_name: "artifactChunk",
    oneof: 0

  field :artifact_complete, 26,
    type: Oll.Protocol.ArtifactTransferComplete,
    json_name: "artifactComplete",
    oneof: 0

  field :artifact_stored, 27,
    type: Oll.Protocol.ArtifactStored,
    json_name: "artifactStored",
    oneof: 0

  field :cancel_job, 28, type: Oll.Protocol.CancelJobRequest, json_name: "cancelJob", oneof: 0

  field :cancel_job_acknowledged, 29,
    type: Oll.Protocol.CancelJobAcknowledged,
    json_name: "cancelJobAcknowledged",
    oneof: 0
end

defmodule Oll.Protocol.PluginRuntime.Service do
  @moduledoc false

  use GRPC.Service, name: "oll.protocol.PluginRuntime", protoc_gen_elixir_version: "0.17.0"

  rpc :Connect, stream(Oll.Protocol.PluginEnvelope), stream(Oll.Protocol.PluginEnvelope)
end

defmodule Oll.Protocol.PluginRuntime.Stub do
  @moduledoc false

  use GRPC.Stub, service: Oll.Protocol.PluginRuntime.Service
end
