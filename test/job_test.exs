defmodule Onelastleaf.PluginSDK.JobTest do
  use Onelastleaf.PluginSDK.SDKCase, async: true

  alias Onelastleaf.PluginSDK.{ActionContext, Cancellation, CancelledError, Host, Job}

  setup context do
    {sender, _transport} = start_sender(context)
    cancellation = Cancellation.new()

    action_context = %ActionContext{
      job_id: uuid(9),
      trace: trace(),
      cancellation: cancellation,
      host: %Host{
        sender: sender,
        maximum_artifact_chunk_bytes: 1_024,
        maximum_call_depth: 8,
        cancellation: cancellation
      },
      parent_call_id: 1
    }

    %{action_context: action_context}
  end

  test "turns raises, throws, and exits into bounded job failures", context do
    cases = [
      {fn _context, _arguments -> raise "raised" end, "raised"},
      {fn _context, _arguments -> throw(:thrown) end, "throw"},
      {fn _context, _arguments -> exit(:exited) end, "exit"}
    ]

    Enum.each(cases, fn {handler, expected} ->
      :ok = Job.run(self(), {"test", handler}, context.action_context, invocation())

      assert_receive {:job_outcome, _job_id, _pid, {:failed, message}}
      assert message =~ expected
      assert String.length(message) <= 4_097
    end)
  end

  test "rejects a handler value that is not an ActionResult", context do
    handler = fn _context, _arguments -> :not_an_action_result end
    :ok = Job.run(self(), {"test", handler}, context.action_context, invocation())

    assert_receive {:job_outcome, _job_id, _pid, {:failed, message}}
    assert message =~ "instead of ActionResult"
  end

  test "does not mistake a user-raised CancelledError for host cancellation", context do
    handler = fn _context, _arguments -> raise CancelledError end
    :ok = Job.run(self(), {"test", handler}, context.action_context, invocation())

    assert_receive {:job_outcome, _job_id, _pid, {:failed, message}}
    assert message =~ "without a cancellation request"
  end

  test "rejects an ActionResult with a non-protobuf value", context do
    handler = fn _context, _arguments ->
      %Onelastleaf.PluginSDK.ActionResult{value: :invalid}
    end

    :ok = Job.run(self(), {"test", handler}, context.action_context, invocation())

    assert_receive {:job_outcome, _job_id, _pid, {:failed, message}}
    assert message =~ "must be a ConfigValue or nil"
  end

  test "rejects ConfigValues the host cannot persist", context do
    invalid_values = [
      {%Oll.Protocol.ConfigValue{}, "kind is required"},
      {%Oll.Protocol.ConfigValue{
         kind:
           {:function_value,
            %Oll.Protocol.ConfigFunctionRef{session_id: "session", function_id: "function"}}
       }, "session-scoped functions"},
      {%Oll.Protocol.ConfigValue{
         kind: {:duration_value, %Google.Protobuf.Duration{seconds: 1, nanos: -1}}
       }, "duration is outside"},
      {nested_list(34), "nesting exceeds"}
    ]

    Enum.each(invalid_values, fn {value, expected} ->
      handler = fn _context, _arguments ->
        %Onelastleaf.PluginSDK.ActionResult{value: value}
      end

      :ok = Job.run(self(), {"test", handler}, context.action_context, invocation())
      assert_receive {:job_outcome, _job_id, _pid, {:failed, message}}
      assert message =~ expected
    end)
  end

  test "accepts ConfigValue nesting through the host-supported depth", context do
    result = %Onelastleaf.PluginSDK.ActionResult{value: nested_list(33)}
    handler = fn _context, _arguments -> result end

    :ok = Job.run(self(), {"test", handler}, context.action_context, invocation())
    assert_receive {:job_outcome, _job_id, _pid, {:succeeded, ^result}}
  end

  test "normalizes invalid UTF-8 exception messages before sending a failure", context do
    handler = fn _context, _arguments ->
      raise RuntimeError, message: :binary.copy(<<255>>, 5_000)
    end

    :ok = Job.run(self(), {"test", handler}, context.action_context, invocation())
    assert_receive {:job_outcome, _job_id, _pid, {:failed, message}}
    assert String.valid?(message)
    assert String.length(message) <= 4_097
  end

  defp invocation do
    %Oll.Protocol.ActionInvocation{action: "test", arguments: []}
  end

  defp nested_list(depth) do
    Enum.reduce(1..depth, %Oll.Protocol.ConfigValue{kind: {:bool_value, true}}, fn _, value ->
      %Oll.Protocol.ConfigValue{
        kind: {:list_value, %Oll.Protocol.ConfigList{values: [value]}}
      }
    end)
  end
end
