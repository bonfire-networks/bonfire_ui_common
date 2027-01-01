defmodule Bonfire.UI.Common.SettingsDrillSummaryLive do
  @moduledoc "The line of a folded settings row: its name, its value cut short, and a caret. Goes first in a `<details class=\"group/drill\">`, which turns the caret when it opens."
  use Bonfire.UI.Common.Web, :stateless_component

  prop name, :string, required: true

  @doc "What the row shows of its value while folded; `nil` for a row with none (eg. a deletion)."
  prop value, :string, default: nil

  @doc "For a row that opens something destructive."
  prop danger, :boolean, default: false

  @doc "An icon before the name, for a row among others that have one."
  slot default
end
