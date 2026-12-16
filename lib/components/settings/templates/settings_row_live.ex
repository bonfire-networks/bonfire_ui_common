defmodule Bonfire.UI.Common.SettingsRowLive do
  @moduledoc "A plain row of a settings group: a name, a line about it, and whatever control the slot holds (a button, a link, an upload). A control that edits a setting has its own component (eg. `SettingsToggleLive`), and a long value folds (`SettingsDrillSummaryLive`)."
  use Bonfire.UI.Common.Web, :stateless_component

  prop name, :string, required: true
  prop description, :string, default: nil

  @doc "data-role of the row (test selector hook)."
  prop role, :string, default: nil

  slot default
end
