defmodule Onelastleaf.PluginSDK.Cancellation do
  @moduledoc "Cooperative cancellation state for one job."

  @enforce_keys [:reference, :state]
  defstruct [:reference, :state]

  @type t :: %__MODULE__{reference: reference(), state: :atomics.atomics_ref()}

  def new do
    state = :atomics.new(1, signed: false)
    %__MODULE__{reference: make_ref(), state: state}
  end

  def cancelled?(%__MODULE__{state: state}), do: :atomics.get(state, 1) == 1

  def check!(%__MODULE__{} = cancellation) do
    if cancelled?(cancellation), do: raise(Onelastleaf.PluginSDK.CancelledError)
    :ok
  end

  def cancel(%__MODULE__{state: state} = cancellation, pid \\ nil) do
    :atomics.put(state, 1, 1)
    if is_pid(pid), do: send(pid, {:oll_cancel, cancellation.reference})
    :ok
  end
end

defmodule Onelastleaf.PluginSDK.CancelledError do
  @moduledoc false
  defexception message: "job was cancelled"
end
