defmodule Bonfire.UI.Common.ExtensionMenuNavLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop nav_items, :list, default: []
  prop page, :any, default: nil
  prop parent_id, :string, default: nil
  prop selected_tab, :any, default: nil
  prop skip_badges, :any, default: false
  prop showing_within, :atom, default: :sidebar

  @doc "The nav items to show: those not excluded from the nav, and those of a module that is enabled for this context. Shared with `Bonfire.UI.Common.NavTilesLive`, so both layouts list the same pages."
  def visible_items(nav_items, context) do
    Enum.filter(nav_items, fn nav ->
      (!nav[:exclude_from_nav] and is_nil(nav[:module])) or
        maybe_module(nav[:module], context)
    end)
  end
end
