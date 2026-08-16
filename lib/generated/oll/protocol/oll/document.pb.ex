defmodule Oll.Protocol.NodeKind do
  @moduledoc false

  use Protobuf,
    enum: true,
    full_name: "oll.protocol.NodeKind",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :NODE_KIND_UNSPECIFIED, 0
  field :NODE_KIND_DOCUMENT, 1
  field :NODE_KIND_DIRECTORY, 2
  field :NODE_KIND_BINARY, 3
end

defmodule Oll.Protocol.DocumentProjection do
  @moduledoc false

  use Protobuf,
    enum: true,
    full_name: "oll.protocol.DocumentProjection",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :DOCUMENT_PROJECTION_UNSPECIFIED, 0
  field :DOCUMENT_PROJECTION_CONTENT, 1
  field :DOCUMENT_PROJECTION_CRDT, 2
end

defmodule Oll.Protocol.DocumentPath do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.DocumentPath",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :value, 1, type: :string
end

defmodule Oll.Protocol.NodeMetadata do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.NodeMetadata",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :path, 1, type: Oll.Protocol.DocumentPath
  field :kind, 2, type: Oll.Protocol.NodeKind, enum: true
  field :catalog_revision, 3, type: Oll.Protocol.CatalogRevision, json_name: "catalogRevision"
  field :media_type, 4, proto3_optional: true, type: :string, json_name: "mediaType"
  field :size_bytes, 5, type: :uint64, json_name: "sizeBytes"
  field :node_id, 6, type: Oll.Protocol.CatalogNodeId, json_name: "nodeId"

  field :document_id, 7,
    proto3_optional: true,
    type: Oll.Protocol.DocumentId,
    json_name: "documentId"

  field :binary_id, 8, proto3_optional: true, type: Oll.Protocol.BinaryId, json_name: "binaryId"

  field :document_revision, 9,
    proto3_optional: true,
    type: Oll.Protocol.DocumentRevision,
    json_name: "documentRevision"

  field :encoding, 10, proto3_optional: true, type: :string
  field :has_byte_order_mark, 11, type: :bool, json_name: "hasByteOrderMark"
end

defmodule Oll.Protocol.CrdtScalar do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CrdtScalar",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  oneof :kind, 0

  field :bool_value, 1, type: :bool, json_name: "boolValue", oneof: 0
  field :integer_value, 2, type: :sint64, json_name: "integerValue", oneof: 0
  field :number_value, 3, type: :double, json_name: "numberValue", oneof: 0
  field :string_value, 4, type: :string, json_name: "stringValue", oneof: 0
  field :bytes_value, 5, type: :bytes, json_name: "bytesValue", oneof: 0

  field :null_value, 6,
    type: Google.Protobuf.NullValue,
    json_name: "nullValue",
    enum: true,
    oneof: 0
end

defmodule Oll.Protocol.CrdtTextMark do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CrdtTextMark",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :start_scalar, 1, type: :uint64, json_name: "startScalar"
  field :end_scalar, 2, type: :uint64, json_name: "endScalar"
  field :name, 3, type: :string
  field :value, 4, type: Oll.Protocol.CrdtScalar
end

defmodule Oll.Protocol.CrdtText do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CrdtText",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :text, 1, type: :string
  field :marks, 2, repeated: true, type: Oll.Protocol.CrdtTextMark
end

defmodule Oll.Protocol.CrdtList do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CrdtList",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :values, 1, repeated: true, type: Oll.Protocol.CrdtValue
  field :movable, 2, type: :bool
end

defmodule Oll.Protocol.CrdtMap.EntriesEntry do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CrdtMap.EntriesEntry",
    map: true,
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :key, 1, type: :string
  field :value, 2, type: Oll.Protocol.CrdtValue
end

defmodule Oll.Protocol.CrdtMap do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CrdtMap",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :entries, 1, repeated: true, type: Oll.Protocol.CrdtMap.EntriesEntry, map: true
end

defmodule Oll.Protocol.CrdtTreeNode.MetadataEntry do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CrdtTreeNode.MetadataEntry",
    map: true,
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :key, 1, type: :string
  field :value, 2, type: Oll.Protocol.CrdtScalar
end

defmodule Oll.Protocol.CrdtTreeNode do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CrdtTreeNode",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :node_id, 1, type: :string, json_name: "nodeId"
  field :parent_id, 2, proto3_optional: true, type: :string, json_name: "parentId"
  field :index_in_parent, 3, proto3_optional: true, type: :uint64, json_name: "indexInParent"
  field :metadata, 4, repeated: true, type: Oll.Protocol.CrdtTreeNode.MetadataEntry, map: true
end

defmodule Oll.Protocol.CrdtTree do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CrdtTree",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :nodes, 1, repeated: true, type: Oll.Protocol.CrdtTreeNode
end

defmodule Oll.Protocol.CrdtCounter do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CrdtCounter",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :value, 1, type: :double
end

defmodule Oll.Protocol.CrdtValue do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CrdtValue",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  oneof :kind, 0

  field :scalar, 1, type: Oll.Protocol.CrdtScalar, oneof: 0
  field :text, 2, type: Oll.Protocol.CrdtText, oneof: 0
  field :list, 3, type: Oll.Protocol.CrdtList, oneof: 0
  field :map, 4, type: Oll.Protocol.CrdtMap, oneof: 0
  field :tree, 5, type: Oll.Protocol.CrdtTree, oneof: 0
  field :counter, 6, type: Oll.Protocol.CrdtCounter, oneof: 0
end

defmodule Oll.Protocol.ReadDocumentRequest do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ReadDocumentRequest",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :path, 1, type: Oll.Protocol.DocumentPath
  field :projection, 2, type: Oll.Protocol.DocumentProjection, enum: true
end

defmodule Oll.Protocol.DocumentSnapshot do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.DocumentSnapshot",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  oneof :representation, 0

  field :metadata, 1, type: Oll.Protocol.NodeMetadata
  field :content, 2, type: :string, oneof: 0
  field :crdt, 3, type: Oll.Protocol.CrdtValue, oneof: 0
end

defmodule Oll.Protocol.ReadDocumentResponse do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ReadDocumentResponse",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :document, 1, type: Oll.Protocol.DocumentSnapshot
end

defmodule Oll.Protocol.ListDirectoryRequest do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ListDirectoryRequest",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :path, 1, type: Oll.Protocol.DocumentPath
  field :recursive, 2, type: :bool
end

defmodule Oll.Protocol.ListDirectoryResponse do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ListDirectoryResponse",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :directory, 1, type: Oll.Protocol.NodeMetadata
  field :entries, 2, repeated: true, type: Oll.Protocol.NodeMetadata
end

defmodule Oll.Protocol.GetDirectoryTreeRequest do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.GetDirectoryTreeRequest",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :root, 1, type: Oll.Protocol.DocumentPath
end

defmodule Oll.Protocol.DirectoryTreeNode do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.DirectoryTreeNode",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :metadata, 1, type: Oll.Protocol.NodeMetadata
  field :children, 2, repeated: true, type: Oll.Protocol.DirectoryTreeNode
end

defmodule Oll.Protocol.GetDirectoryTreeResponse do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.GetDirectoryTreeResponse",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :root, 1, type: Oll.Protocol.DirectoryTreeNode
end

defmodule Oll.Protocol.CrdtPathSegment do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CrdtPathSegment",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  oneof :kind, 0

  field :map_key, 1, type: :string, json_name: "mapKey", oneof: 0
  field :list_index, 2, type: :uint64, json_name: "listIndex", oneof: 0
  field :tree_node_id, 3, type: :string, json_name: "treeNodeId", oneof: 0
end

defmodule Oll.Protocol.CrdtObjectPath do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CrdtObjectPath",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :segments, 1, repeated: true, type: Oll.Protocol.CrdtPathSegment
end

defmodule Oll.Protocol.ReadCrdtRequest do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ReadCrdtRequest",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :document, 1, type: Oll.Protocol.DocumentPath
  field :object, 2, type: Oll.Protocol.CrdtObjectPath
end

defmodule Oll.Protocol.ReadCrdtResponse do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ReadCrdtResponse",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :revision, 1, type: Oll.Protocol.DocumentRevision
  field :value, 2, type: Oll.Protocol.CrdtValue
end

defmodule Oll.Protocol.MapSet do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.MapSet",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :target, 1, type: Oll.Protocol.CrdtObjectPath
  field :key, 2, type: :string
  field :value, 3, type: Oll.Protocol.CrdtValue
end

defmodule Oll.Protocol.MapDelete do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.MapDelete",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :target, 1, type: Oll.Protocol.CrdtObjectPath
  field :key, 2, type: :string
end

defmodule Oll.Protocol.ListInsert do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ListInsert",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :target, 1, type: Oll.Protocol.CrdtObjectPath
  field :index, 2, type: :uint64
  field :values, 3, repeated: true, type: Oll.Protocol.CrdtValue
end

defmodule Oll.Protocol.ListDelete do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ListDelete",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :target, 1, type: Oll.Protocol.CrdtObjectPath
  field :index, 2, type: :uint64
  field :count, 3, type: :uint64
end

defmodule Oll.Protocol.ListMove do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ListMove",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :target, 1, type: Oll.Protocol.CrdtObjectPath
  field :index, 2, type: :uint64
  field :count, 3, type: :uint64
  field :destination, 4, type: :uint64
end

defmodule Oll.Protocol.TextInsert do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.TextInsert",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :target, 1, type: Oll.Protocol.CrdtObjectPath
  field :scalar_index, 2, type: :uint64, json_name: "scalarIndex"
  field :text, 3, type: :string
end

defmodule Oll.Protocol.TextDelete do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.TextDelete",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :target, 1, type: Oll.Protocol.CrdtObjectPath
  field :scalar_index, 2, type: :uint64, json_name: "scalarIndex"
  field :scalar_count, 3, type: :uint64, json_name: "scalarCount"
end

defmodule Oll.Protocol.TextMark do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.TextMark",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :target, 1, type: Oll.Protocol.CrdtObjectPath
  field :start_scalar, 2, type: :uint64, json_name: "startScalar"
  field :end_scalar, 3, type: :uint64, json_name: "endScalar"
  field :name, 4, type: :string
  field :value, 5, type: Oll.Protocol.CrdtScalar
end

defmodule Oll.Protocol.TextUnmark do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.TextUnmark",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :target, 1, type: Oll.Protocol.CrdtObjectPath
  field :start_scalar, 2, type: :uint64, json_name: "startScalar"
  field :end_scalar, 3, type: :uint64, json_name: "endScalar"
  field :name, 4, type: :string
end

defmodule Oll.Protocol.CounterIncrement do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CounterIncrement",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :target, 1, type: Oll.Protocol.CrdtObjectPath
  field :delta, 2, type: :double
end

defmodule Oll.Protocol.TreeCreateNode.MetadataEntry do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.TreeCreateNode.MetadataEntry",
    map: true,
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :key, 1, type: :string
  field :value, 2, type: Oll.Protocol.CrdtScalar
end

defmodule Oll.Protocol.TreeCreateNode do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.TreeCreateNode",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :target, 1, type: Oll.Protocol.CrdtObjectPath
  field :node_id, 2, type: :string, json_name: "nodeId"
  field :parent_id, 3, proto3_optional: true, type: :string, json_name: "parentId"
  field :index, 4, type: :uint64
  field :metadata, 5, repeated: true, type: Oll.Protocol.TreeCreateNode.MetadataEntry, map: true
end

defmodule Oll.Protocol.TreeDeleteNode do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.TreeDeleteNode",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :target, 1, type: Oll.Protocol.CrdtObjectPath
  field :node_id, 2, type: :string, json_name: "nodeId"
end

defmodule Oll.Protocol.TreeMoveNode do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.TreeMoveNode",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :target, 1, type: Oll.Protocol.CrdtObjectPath
  field :node_id, 2, type: :string, json_name: "nodeId"
  field :parent_id, 3, proto3_optional: true, type: :string, json_name: "parentId"
  field :index, 4, type: :uint64
end

defmodule Oll.Protocol.TreeSetMetadata do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.TreeSetMetadata",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :target, 1, type: Oll.Protocol.CrdtObjectPath
  field :node_id, 2, type: :string, json_name: "nodeId"
  field :key, 3, type: :string
  field :value, 4, proto3_optional: true, type: Oll.Protocol.CrdtScalar
end

defmodule Oll.Protocol.CrdtOperation do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CrdtOperation",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  oneof :operation, 0

  field :map_set, 1, type: Oll.Protocol.MapSet, json_name: "mapSet", oneof: 0
  field :map_delete, 2, type: Oll.Protocol.MapDelete, json_name: "mapDelete", oneof: 0
  field :list_insert, 3, type: Oll.Protocol.ListInsert, json_name: "listInsert", oneof: 0
  field :list_delete, 4, type: Oll.Protocol.ListDelete, json_name: "listDelete", oneof: 0
  field :list_move, 5, type: Oll.Protocol.ListMove, json_name: "listMove", oneof: 0
  field :text_insert, 6, type: Oll.Protocol.TextInsert, json_name: "textInsert", oneof: 0
  field :text_delete, 7, type: Oll.Protocol.TextDelete, json_name: "textDelete", oneof: 0
  field :text_mark, 8, type: Oll.Protocol.TextMark, json_name: "textMark", oneof: 0
  field :text_unmark, 9, type: Oll.Protocol.TextUnmark, json_name: "textUnmark", oneof: 0

  field :counter_increment, 10,
    type: Oll.Protocol.CounterIncrement,
    json_name: "counterIncrement",
    oneof: 0

  field :tree_create_node, 11,
    type: Oll.Protocol.TreeCreateNode,
    json_name: "treeCreateNode",
    oneof: 0

  field :tree_delete_node, 12,
    type: Oll.Protocol.TreeDeleteNode,
    json_name: "treeDeleteNode",
    oneof: 0

  field :tree_move_node, 13, type: Oll.Protocol.TreeMoveNode, json_name: "treeMoveNode", oneof: 0

  field :tree_set_metadata, 14,
    type: Oll.Protocol.TreeSetMetadata,
    json_name: "treeSetMetadata",
    oneof: 0
end

defmodule Oll.Protocol.CatalogRevisionPrecondition do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CatalogRevisionPrecondition",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :catalog_node_id, 1, type: Oll.Protocol.CatalogNodeId, json_name: "catalogNodeId"
  field :unchanged_since, 2, type: Oll.Protocol.CatalogRevision, json_name: "unchangedSince"
end

defmodule Oll.Protocol.DocumentRevisionPrecondition do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.DocumentRevisionPrecondition",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :document_id, 1, type: Oll.Protocol.DocumentId, json_name: "documentId"
  field :unchanged_since, 2, type: Oll.Protocol.DocumentRevision, json_name: "unchangedSince"
end

defmodule Oll.Protocol.CommitPrecondition do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CommitPrecondition",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  oneof :condition, 0

  field :catalog_unchanged, 1,
    type: Oll.Protocol.CatalogRevisionPrecondition,
    json_name: "catalogUnchanged",
    oneof: 0

  field :document_unchanged, 2,
    type: Oll.Protocol.DocumentRevisionPrecondition,
    json_name: "documentUnchanged",
    oneof: 0

  field :must_exist, 3, type: Oll.Protocol.DocumentPath, json_name: "mustExist", oneof: 0
  field :must_not_exist, 4, type: Oll.Protocol.DocumentPath, json_name: "mustNotExist", oneof: 0
end

defmodule Oll.Protocol.CreateDirectory do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CreateDirectory",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :path, 1, type: Oll.Protocol.DocumentPath
end

defmodule Oll.Protocol.CreateDocument do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CreateDocument",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :path, 1, type: Oll.Protocol.DocumentPath
  field :media_type, 2, type: :string, json_name: "mediaType"
  field :content, 3, type: :string
end

defmodule Oll.Protocol.ReplaceDocument do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ReplaceDocument",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :path, 1, type: Oll.Protocol.DocumentPath
  field :content, 2, type: :string
  field :media_type, 3, proto3_optional: true, type: :string, json_name: "mediaType"
end

defmodule Oll.Protocol.SpliceDocumentText do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.SpliceDocumentText",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :path, 1, type: Oll.Protocol.DocumentPath
  field :scalar_index, 2, type: :uint64, json_name: "scalarIndex"
  field :delete_scalar_count, 3, type: :uint64, json_name: "deleteScalarCount"
  field :insert_text, 4, type: :string, json_name: "insertText"
end

defmodule Oll.Protocol.DeleteNode do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.DeleteNode",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :path, 1, type: Oll.Protocol.DocumentPath
  field :recursive, 2, type: :bool
end

defmodule Oll.Protocol.MoveNode do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.MoveNode",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :source, 1, type: Oll.Protocol.DocumentPath
  field :destination, 2, type: Oll.Protocol.DocumentPath
end

defmodule Oll.Protocol.ApplyCrdtOperations do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.ApplyCrdtOperations",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :document, 1, type: Oll.Protocol.DocumentPath
  field :operations, 2, repeated: true, type: Oll.Protocol.CrdtOperation
end

defmodule Oll.Protocol.DocumentMutation do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.DocumentMutation",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  oneof :mutation, 0

  field :create_directory, 1,
    type: Oll.Protocol.CreateDirectory,
    json_name: "createDirectory",
    oneof: 0

  field :create_document, 2,
    type: Oll.Protocol.CreateDocument,
    json_name: "createDocument",
    oneof: 0

  field :replace_document, 3,
    type: Oll.Protocol.ReplaceDocument,
    json_name: "replaceDocument",
    oneof: 0

  field :splice_document_text, 4,
    type: Oll.Protocol.SpliceDocumentText,
    json_name: "spliceDocumentText",
    oneof: 0

  field :delete_node, 5, type: Oll.Protocol.DeleteNode, json_name: "deleteNode", oneof: 0
  field :move_node, 6, type: Oll.Protocol.MoveNode, json_name: "moveNode", oneof: 0

  field :apply_crdt_operations, 7,
    type: Oll.Protocol.ApplyCrdtOperations,
    json_name: "applyCrdtOperations",
    oneof: 0
end

defmodule Oll.Protocol.CommitDocumentsRequest do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CommitDocumentsRequest",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :operation_id, 1, type: :string, json_name: "operationId"
  field :preconditions, 2, repeated: true, type: Oll.Protocol.CommitPrecondition
  field :mutations, 3, repeated: true, type: Oll.Protocol.DocumentMutation
end

defmodule Oll.Protocol.UpdatedNode do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.UpdatedNode",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :path, 1, type: Oll.Protocol.DocumentPath
  field :catalog_node_id, 2, type: Oll.Protocol.CatalogNodeId, json_name: "catalogNodeId"

  field :catalog_revision, 3,
    proto3_optional: true,
    type: Oll.Protocol.CatalogRevision,
    json_name: "catalogRevision"

  field :document_id, 4,
    proto3_optional: true,
    type: Oll.Protocol.DocumentId,
    json_name: "documentId"

  field :document_revision, 5,
    proto3_optional: true,
    type: Oll.Protocol.DocumentRevision,
    json_name: "documentRevision"

  field :binary_id, 6, proto3_optional: true, type: Oll.Protocol.BinaryId, json_name: "binaryId"
  field :deleted, 7, type: :bool
end

defmodule Oll.Protocol.CommitDocumentsResponse do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CommitDocumentsResponse",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :operation_id, 1, type: :string, json_name: "operationId"

  field :updated_nodes, 2,
    repeated: true,
    type: Oll.Protocol.UpdatedNode,
    json_name: "updatedNodes"
end

defmodule Oll.Protocol.CatalogRevisionConflict do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.CatalogRevisionConflict",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :catalog_node_id, 1, type: Oll.Protocol.CatalogNodeId, json_name: "catalogNodeId"
  field :expected, 2, type: Oll.Protocol.CatalogRevision
  field :actual, 3, proto3_optional: true, type: Oll.Protocol.CatalogRevision
  field :exists, 4, type: :bool
end

defmodule Oll.Protocol.DocumentRevisionConflict do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.DocumentRevisionConflict",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  field :document_id, 1, type: Oll.Protocol.DocumentId, json_name: "documentId"
  field :expected, 2, type: Oll.Protocol.DocumentRevision
  field :actual, 3, proto3_optional: true, type: Oll.Protocol.DocumentRevision
  field :exists, 4, type: :bool
end

defmodule Oll.Protocol.RevisionConflictDetail do
  @moduledoc false

  use Protobuf,
    full_name: "oll.protocol.RevisionConflictDetail",
    protoc_gen_elixir_version: "0.17.0",
    syntax: :proto3

  oneof :conflict, 0

  field :catalog, 1, type: Oll.Protocol.CatalogRevisionConflict, oneof: 0
  field :document, 2, type: Oll.Protocol.DocumentRevisionConflict, oneof: 0
end
