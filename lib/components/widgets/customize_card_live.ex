defmodule Bonfire.UI.Common.CustomizeCardLive do
  @moduledoc """
  The card above Customize's bar (`EditWidgetsBarLive`): the Look and Habits tabs, each a few of the member's own settings saved as they change, so the page behind restyles live. Only the panel of the current tab shows (`data-customize-tab` on the bar).

  Every row writes through `Bonfire.Common.Settings:set`, as on the settings pages; "Use instance defaults" deletes the tab's keys, so the instance's values apply again.
  """
  use Bonfire.UI.Common.Web, :stateless_component
  alias Phoenix.LiveView.JS

  @doc "The settings scope written to: the member's own."
  prop scope, :any, default: :user

  @look_keys ["ui:theme:ui_preset", "ui:theme:accent", "ui:theme:icon_weight", "ui:font_family"]
  @habits_keys [
    "Elixir.Bonfire.UI.Social.Activity.MediaLive:autoplay",
    "Elixir.Bonfire.UI.Social.Activity.MediaLive:hide",
    "ui:infinite_scroll",
    "ui:show_activity_counts",
    "Elixir.Bonfire.UI.Common.BadgeCounterLive:highlight"
  ]

  @doc "Deletes a tab's keys at the given scope. Look ends with `reset_theme`, which also clears the theme mode and pushes the theme back live."
  def reset_tab(tab, scope) do
    keys = %{"look" => @look_keys, "habits" => @habits_keys}[tab]

    js =
      Enum.reduce(keys, %JS{}, fn key, js ->
        JS.push(js, "Bonfire.Common.Settings:delete",
          value: %{keys: key, scope: scope, _quiet: "true"}
        )
      end)

    if tab == "look",
      do: JS.push(js, "Bonfire.Common.Settings:reset_theme", value: %{scope: scope}),
      else: js
  end
end
