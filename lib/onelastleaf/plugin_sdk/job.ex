defmodule Onelastleaf.PluginSDK.Job do
  @moduledoc false

  alias Onelastleaf.PluginSDK.{ActionContext, ActionResult, CancelledError}

  @maximum_error_characters 4_096

  def run(owner, {_description, handler}, context, invocation) do
    context = ActionContext.initialize_job_state(context)
    outcome = invoke(handler, context, invocation.arguments)
    send(owner, {:job_outcome, context.job_id, self(), outcome})
    :ok
  end

  def terminal_update(job_id, {:succeeded, %ActionResult{} = result}) do
    %Oll.Protocol.JobUpdate{
      job_id: %Oll.Protocol.PluginJobId{value: job_id},
      state: :JOB_STATE_SUCCEEDED,
      progress: 1.0,
      result: result.value,
      artifacts: result.artifacts
    }
  end

  def terminal_update(job_id, {:failed, message}) do
    failed_update(job_id, :ERROR_CODE_INTERNAL, message)
  end

  def exited_update(job_id, reason) do
    failed_update(
      job_id,
      :ERROR_CODE_INTERNAL,
      "action process exited before reporting an outcome: #{format_term(reason)}"
    )
  end

  defp invoke(handler, context, arguments) do
    try do
      case handler.(context, arguments) do
        %ActionResult{} = result ->
          ActionContext.check_cancellation!(context)
          ActionContext.validate_result!(context, result)
          {:succeeded, result}

        other ->
          raise "action returned #{format_term(other)} instead of ActionResult"
      end
    rescue
      CancelledError ->
        if ActionContext.cancelled?(context) do
          :cancelled
        else
          {:failed, "action raised CancelledError without a cancellation request"}
        end

      error ->
        {:failed, error |> safe_exception_message() |> truncate()}
    catch
      kind, reason ->
        {:failed, truncate("action #{kind}: #{format_term(reason)}")}
    end
  end

  defp failed_update(job_id, code, message) do
    %Oll.Protocol.JobUpdate{
      job_id: %Oll.Protocol.PluginJobId{value: job_id},
      state: :JOB_STATE_FAILED,
      progress: 1.0,
      error: %Oll.Protocol.ProtocolError{code: code, message: truncate(message)}
    }
  end

  defp format_term(term) do
    inspect(term, limit: 50, printable_limit: 2_048, width: 80)
  end

  defp truncate(message) do
    message = if String.valid?(message), do: message, else: format_term(message)

    if String.length(message) > @maximum_error_characters do
      String.slice(message, 0, @maximum_error_characters) <> "…"
    else
      message
    end
  end

  defp safe_exception_message(error) do
    Exception.message(error)
  rescue
    _nested_error -> format_term(error)
  end
end
