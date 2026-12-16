defmodule Bonfire.UI.Common.SettingsViewsLive.IconsLive do
  use Bonfire.UI.Common.Web, :stateless_component

  # its link in the settings nav (a link page, see `Bonfire.Common.Settings.declare_settings_category/2`)
  Bonfire.Common.Settings.declare_settings_category(:advanced_icons,
    name: l("Icons"),
    parent: :advanced,
    link: "/settings/instance/icons",
    scopes: [:instance],
    order: 10,
    if: {Bonfire.UI.Me.SettingsNavConditions, :dev?}
  )

  prop selected_tab, :any, default: nil
end
