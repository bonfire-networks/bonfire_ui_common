defmodule Bonfire.UI.Common.PageHeaderLive do
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "Title to show in header. Only used if no default slot is set"
  prop page_title, :string, default: nil
  # prop selected_tab, :any, default: nil
  prop page, :any, default: nil
  prop back, :any, default: nil
  prop back_type, :any, default: nil
  @doc "Whether `back` is a live patch, see `Bonfire.UI.Common.BackButtonLive`"
  prop back_patch, :boolean, default: false

  @doc "Whether phones get the menu button, in place of `back` if there is one, see `Bonfire.UI.Common.LayoutLive.show_menu?/1`"
  prop show_menu, :boolean, default: false

  @doc "An avatar before the title, `%{id, src, name, object}`; no `src` draws the object's tile."
  prop page_header_icon, :any, default: nil

  @doc "Where the page lives, as `%{name: _, path: _, icon_url: _}` (eg. the group a thread was posted in), shown as \"<title> in <name>\""
  prop page_title_context, :any, default: nil
  prop extra, :string, default: nil
  prop show_right_actions, :boolean, default: true
  prop show_widgets_toggle, :boolean, default: true
  prop showing_within, :atom, default: nil

  # beside the settings' scope switch a long title gets a second line on a phone; elsewhere the header keeps to one
  defp settings_page?(context),
    do:
      context[:current_view] in [Bonfire.UI.Me.SettingsLive, Bonfire.UI.Me.InstanceSettingsLive]

  slot default
  slot breadcrumbs
  slot right_action
end
