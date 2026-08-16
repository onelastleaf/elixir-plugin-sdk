# onelastleaf Elixir plugin SDK

The official Hex-ready runtime for trusted onelastleaf process plugins.

```elixir
alias Onelastleaf.PluginSDK.{ActionResult, Plugin}

Plugin.new!("org.example.echo", "0.1.0")
|> Plugin.action("echo", "Echo arguments", fn _context, arguments ->
  ActionResult.string(Enum.join(arguments, " "))
end)
|> Plugin.run!()
```
