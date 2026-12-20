defmodule Bonfire.UI.Common.CustomizeCardLive do
  @moduledoc """
  The card above Customize's bar (`EditWidgetsBarLive`): the Look and Habits tabs, each a few of the member's own settings saved as they change, so the page behind restyles live. Only the panel of the current tab shows (`data-customize-tab` on the bar).

  Every row writes through `Bonfire.Common.Settings:set`, as on the settings pages; "Use instance defaults" deletes the tab's keys, so the instance's values apply again.

  The card is on every page with widgets, hidden. The Typeface row links one stylesheet per font, so it renders only once the Look tab is first opened (`load`, pushed by `EditWidgetsBarLive.show_tab/2`), and a page load doesn't fetch every font's CSS.
  """
  use Bonfire.UI.Common.Web, :stateful_component
  alias Phoenix.LiveView.JS

  @doc "The settings scope written to: the member's own."
  prop scope, :any, default: :user

  @doc "Whether the Look tab has been opened, which renders the Typeface row."
  data look_loaded, :boolean, default: false

  @look_keys [
    "ui:theme:ui_preset",
    "ui:theme:accent",
    "ui:theme:icon_weight",
    "ui:nav_layout",
    "ui:font_family"
  ]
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
      do:
        JS.push(js, "Bonfire.Common.Settings:reset_theme",
          value: %{scope: scope, _quiet: "true"}
        ),
      else: js
  end

  def handle_event("load", _params, socket),
    do: {:noreply, assign(socket, look_loaded: true)}
end
