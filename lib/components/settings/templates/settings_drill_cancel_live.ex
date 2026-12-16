defmodule Bonfire.UI.Common.SettingsDrillCancelLive do
  @moduledoc "The Cancel button of a folded settings row: resets its form and folds the `<details>` whose id is `drill`."
  use Bonfire.UI.Common.Web, :stateless_component

  prop drill, :string, required: true
end
