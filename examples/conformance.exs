alias Onelastleaf.PluginSDK.{ActionContext, ActionResult, Plugin}

echo = fn _context, arguments ->
  ActionResult.string(Enum.join(arguments, " "))
end

wait = fn context, _arguments ->
  until_cancelled = fn recur ->
    if ActionContext.cancelled?(context) do
      ActionContext.check_cancellation!(context)
    else
      Process.sleep(1)
      recur.(recur)
    end
  end

  until_cancelled.(until_cancelled)
end

host = fn context, _arguments ->
  {:ok, %{value: %{kind: {:function_value, function}}}} = ActionContext.get_config(context)

  {:ok, %{results: [%{kind: {:string_value, function_result}}]}} =
    ActionContext.invoke_config_function(context, function, [
      %Oll.Protocol.ConfigValue{kind: {:string_value, "config"}}
    ])

  read = %Oll.Protocol.ReadDocumentRequest{
    path: %Oll.Protocol.DocumentPath{value: "/conformance.md"},
    projection: :DOCUMENT_PROJECTION_CONTENT
  }

  {:ok, %{result: {:read_document, %{document: %{representation: {:content, document}}}}}} =
    ActionContext.host_call(context, {:read_document, read})

  :ok =
    ActionContext.log(
      context,
      :LOG_LEVEL_INFO,
      "conformance",
      "host action complete"
    )

  ActionResult.string(function_result <> "|" <> document)
end

artifact = fn context, _arguments ->
  chunks = ["artifact ", "payload"]

  descriptor = %Oll.Protocol.ArtifactDescriptor{
    artifact_id: %Oll.Protocol.PluginArtifactId{
      value: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
    },
    file_name: "conformance.txt",
    media_type: "text/plain",
    size_bytes: 16,
    sha256: :crypto.hash(:sha256, "artifact payload")
  }

  {:ok, _stored} = ActionContext.store_artifact(context, descriptor, chunks)
  %ActionResult{value: ActionResult.string("artifact").value, artifacts: [descriptor]}
end

Plugin.new!("org.onelastleaf.conformance", "0.1.0")
|> Plugin.action("echo", "Echo arguments", echo)
|> Plugin.action("wait", "Wait for cancellation", wait)
|> Plugin.action("host", "Exercise host capabilities", host)
|> Plugin.action("artifact", "Exercise artifact transfer", artifact)
|> Plugin.run!()
