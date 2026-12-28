defmodule Bonfire.UI.Common.NavTilesLive do
  @moduledoc """
  The "Tiles" layout of the sidebar nav, which a member picks in Customize › Look (`[:ui, :nav_layout]`): the nav's links, plus Feeds (in place of Home) and Bookmarks from `Bonfire.UI.Social.FeedsNavLive`, as a grid of tiles, five per row, icon only with the name in a tooltip, all in one neutral colour (the current page's a stronger fill, `.nav-tile-page` in `app.css`), with the unseen dot of `BadgeCounterLive` on the icon, as in the phone dock. The nav's other components (eg. the groups) follow below as in the "Classic" rows.

  Rendered in place of `ExtensionMenuNavLive` by `PersistentLive`, the layout's skeleton and the pre-connect `NavSidebarLive`, so all three keep the same height.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  alias Bonfire.UI.Common.ExtensionMenuNavLive
  alias Bonfire.UI.Common.LinkWidgetLive

  prop nav_items, :list, default: []
  prop page, :any, default: nil
  prop selected_tab, :any, default: nil
  prop parent_id, :string, default: nil
  prop skip_badges, :boolean, default: false

  @doc "Whether to render the nav's other components (eg. the groups) below the tiles. The skeleton sketches them instead."
  prop with_widgets, :boolean, default: true

  @layouts ~w(classic tiles)
  @default_layout "classic"

  @doc """
  The scope's chosen sidebar layout, `"classic"` (rows) or `"tiles"`, falling back through user, account and instance settings to Classic. Unknown values also resolve to Classic.
  """
  def nav_layout(assigns) do
    context = current_user(assigns) || current_account_or_id(assigns) || Map.get(assigns, :conn)

    Settings.declare_and_get(
      [
        category: :appearance_look,
        order: 2,
        name: l("Menu"),
        description: l("How the sidebar shows your pages"),
        scopes: [:user, :instance],
        # a literal, not `@layouts`: the settings code page reads declarations from the source, where an attribute is not resolved
        type: {:enum, ~w(classic tiles)},
        labels: %{"classic" => l("List"), "tiles" => l("Tiles")}
      ],
      [:ui, :nav_layout],
      @default_layout,
      context
    )
    |> normalize_layout()
  end

  @doc "The layout a scope falls back to when it hasn't chosen one: the instance's, or Classic. Ignores the member's own choice, so the Look row can preselect the instance default."
  def default_nav_layout do
    Settings.get([:ui, :nav_layout], @default_layout, scope: :instance)
    |> normalize_layout()
  end

  @doc """
  Normalises a stored layout to one of the known ones.

      iex> normalize_layout(:tiles)
      "tiles"
      iex> normalize_layout("classic")
      "classic"
      iex> normalize_layout("grid")
      "classic"
      iex> normalize_layout(nil)
      "classic"
  """
  def normalize_layout(layout) when is_atom(layout) and not is_nil(layout),
    do: normalize_layout(Atom.to_string(layout))

  def normalize_layout(layout) when layout in @layouts, do: layout
  def normalize_layout(_), do: @default_layout

  @doc """
  The name a tile has for its tooltip and for screen readers: "Messages" for "Direct Messages", as the phone dock says; the Classic row keeps its full name.

      iex> tile_label("messages", "Direct Messages")
      "Messages"
      iex> tile_label("events", "Events")
      "Events"
  """
  def tile_label("messages", _label), do: l("Messages")
  def tile_label(_page, label), do: label

  def render(assigns) do
    context = assigns[:__context__]

    nav_items = ExtensionMenuNavLive.visible_items(assigns[:nav_items] || [], context)

    {links, widgets} = Enum.split_with(nav_items, &(&1[:type] == :link))

    feeds? = Enum.any?(widgets, &(&1[:module] == Bonfire.UI.Social.FeedsNavLive))

    # Feeds becomes tiles but keeps its place, disabled, so the other widgets keep the positions, and so the component ids, they have in Classic: switching layout then updates the groups list instead of mounting a second one, which would subscribe again and lose its dots
    widgets =
      Enum.map(widgets, fn widget ->
        if widget[:module] == Bonfire.UI.Social.FeedsNavLive,
          do: Map.put(widget, :type, :disabled),
          else: widget
      end)

    tiles =
      case if(feeds?, do: feed_tiles(assigns), else: []) do
        # Feeds takes Home's place, so the tiles fit one row: the user menu and the phone dock still link to the dashboard
        [feeds | others] ->
          links = Enum.reject(links, &(&1[:page] == "home"))
          [feeds] ++ Enum.map(links, &link_tile(&1, assigns)) ++ others

        # no feeds in this nav: keep Home
        [] ->
          Enum.map(links, &link_tile(&1, assigns))
      end

    assigns
    |> assign(tiles: tiles, widgets: widgets)
    |> render_sface()
  end

  defp link_tile(item, assigns) do
    context = assigns[:__context__]
    page = to_string(item[:page] || "")

    label =
      localise_dynamic(
        item[:text] || item[:name],
        item[:extension] || item[:module] || __MODULE__
      )

    %{
      href: if(is_function(item[:href]), do: item[:href].(context), else: item[:href]),
      label: tile_label(page, label),
      icon: LinkWidgetLive.fill_icon(item[:icon]),
      active?: LinkWidgetLive.active?(assigns[:page], assigns[:selected_tab], item, context),
      badge: item[:badge]
    }
  end

  # Feeds and Bookmarks aren't nav links: `FeedsNavLive` builds them
  defp feed_tiles(assigns) do
    maybe_apply(Bonfire.UI.Social.FeedsNavLive, :links, [assigns], fallback_return: [])
    |> Enum.map(&Map.merge(&1, %{badge: nil}))
  end
end
