defmodule Bonfire.UI.Common.SettingsGroupLive do
  @moduledoc "A titled group of settings rows on a hand-written settings page, with the look of the generated pages' groups (the `settings-group` style). Each direct child of the slot is a row: `SettingsRowLive`, a `<details>` with `SettingsDrillSummaryLive`, or a form around a settings control."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "The group's DOM id, also used for its heading's."
  prop id, :string, required: true
  prop title, :string, default: nil
  prop description, :string, default: nil

  slot default, required: true
end
