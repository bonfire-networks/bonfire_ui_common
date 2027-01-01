defmodule Bonfire.UI.Common.SettingsWidgetsLive do
  @moduledoc """
  A page's widgets on a settings page: a list per area (eg. the dashboard's main area and sidebar) with every option each widget has (`Bonfire.UI.Common.WidgetRowsLive`). For a person's own page, "Use instance defaults" ends it.

  The settings view sets up `widgets_editing` with `Bonfire.UI.Common.Widgets.LiveHandler.assign_settings_page/4` (which also handles the edits) and passes it as `widgets`.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "The page whose widgets these are, eg. `Bonfire.Web.Views.DashboardLive`."
  prop place, :atom, required: true

  @doc "The view's `widgets_editing`, from `Bonfire.UI.Common.Widgets.LiveHandler.assign_settings_page/4`."
  prop widgets, :map, default: %{}

  prop scope, :any, default: nil

  @doc "What the list is called when the page has a single area, which then has no heading."
  prop label, :string, default: nil
end
