defmodule Bonfire.UI.Common.LayoutLive do
  @moduledoc """
  A simple Surface stateless component that sets default assigns needed for every view (eg. used in nav) and then shows some global components and the @inner_content
  """
  use Bonfire.UI.Common.Web, :stateless_component

  prop conn, :any, default: nil
  prop page, :string, default: nil
  prop page_title, :string, default: nil
  prop selected_tab, :any, default: nil

  # prop current_account, :any, default: nil
  prop current_account_id, :any, default: nil
  # prop current_user, :any, default: nil
  prop current_user_id, :any, default: nil

  # prop current_app, :any, default: nil
  prop flash, :any, default: nil
  prop csrf_token, :any, default: nil

  @doc "Whether this tab runs assets from before the last deploy (set by `Bonfire.UI.Common.LivePlugs.StaticChanged`), for the app card to offer a reload."
  prop static_changed, :boolean, default: false
  prop instance_settings, :any, default: nil

  prop notification, :any, default: nil

  prop object_id, :string, default: nil
  prop post_id, :string, default: nil
  prop context_id, :string, default: nil
  prop reply_to_id, :string, default: nil
  prop showing_within, :atom, default: nil

  @doc "`true` for no page header, or `:desktop` to still give members one on phones, where it holds the menu button"
  prop no_header, :any, default: false
  prop no_mobile_header, :boolean, default: false
  prop hide_mobile_dock, :boolean, default: false
  # prop force_live, :boolean, default: false

  prop inner_content, :any, default: nil
  prop nav_items, :any, default: nil
  prop without_secondary_widgets, :boolean, default: false
  prop without_sidebar, :boolean, default: nil

  @doc "Hides the general compose buttons (sidebar and mobile dock) but keeps their space, so nothing around them moves. The composer stays mounted, so an open draft and the keyboard shortcut keep working."
  prop hide_smart_input_btn, :boolean, default: false
  prop full_width, :boolean, default: false
  prop sidebar_widgets, :list, default: []

  @doc "The widgets shown on every page, under the page's own (set by `Bonfire.UI.Common.LivePlugs.LayoutWidgets`)."
  prop layout_widgets, :list, default: []
  prop back, :any, default: nil
  # whether `back` is a live patch, see `Bonfire.UI.Common.BackButtonLive`
  prop back_patch, :boolean, default: false
  prop extra, :string, default: false
  prop page_header_aside, :any, default: nil
  # see `Bonfire.UI.Common.PageHeaderLive`
  prop page_header_icon, :any, default: nil

  # `%{name, path, icon_url}` of where the page lives (eg. a thread's group), shown after the title
  prop page_title_context, :any, default: nil

  prop smart_input_opts, :any, default: %{}
  prop create_object_type, :any, default: nil
  prop to_circles, :list, default: []
  prop exclude_circles, :list, default: []
  prop to_boundaries, :any, default: nil

  # TODO: remove, replaced by `layout_widgets` (see `Bonfire.UI.Common.LivePlugs.LayoutWidgets`), which shows any listed widget rather than only the feedback one
  # @doc """
  # Whether a widget is shown on every page: a flavour lists it with `config :bonfire_ui_common, Bonfire.UI.Common.LayoutLive, widgets: [layout: [id]]`, and an admin can turn it off with `[Bonfire.UI.Common.LayoutLive, :include, id]`. Instance scope only, since guests see it too.
  # """
  # def widget?(id) do
  #   id in Bonfire.Common.E.e(Bonfire.Common.Config.get([__MODULE__, :widgets], []), :layout, []) and
  #     Bonfire.Common.Config.get([__MODULE__, :include, id], true,
  #       name: l("Show on every page"),
  #       description: l("Whether this widget is shown on every page.")
  #     ) != false
  # end

  def render(_, assigns) do
    import Bonfire.UI.Common.Timing

    assigns =
      time_section :lv_layout_prepare do
        prepare_assigns(assigns)
      end

    time_section :lv_layout_template do
      render(assigns)
    end
  end

  # @decorate time()
  # render_sface_or_native(prepare_assigns_fn: :prepare_assigns)

  # which mobile dock tab is the current page, worked out once per render for both its look (`dock-active`) and `aria-current`
  defp dock_active(%{__context__: context, page: page, selected_tab: selected_tab}) do
    %{
      # the dashboard assigns `page: "about"`, so Home also matches by URL
      home:
        Bonfire.UI.Common.NavSidebarLive.nav_active?(context, page,
          pages: ["home"],
          paths: ["/dashboard"]
        ),
      groups: page in [:groups, "groups"],
      search: page in [:search, "search"],
      messages: page in [:messages, "messages"] or selected_tab in [:messages, "messages"],
      notifications: page in [:notifications, "notifications"]
    }
  end

  # pages the dock or the main menu link straight to, which set `back` for desktop. A top-level page without a `back` (the dashboard, feeds) needs no entry.
  @top_level_pages ["groups", "notifications", "messages", "events", "search"]

  @doc """
  Whether the page header shows the menu button on phones: for members, on top-level pages and on any page that has no back button. Never where `without_sidebar` is `true`, as there is no drawer to open: such a page should set `back`.

      iex> show_menu?(%{current_user_id: "me", page: "groups", back: true})
      true
      iex> show_menu?(%{current_user_id: "me", page: "topic", back: "/groups"})
      false
      iex> show_menu?(%{current_user_id: "me", page: "about", back: false})
      true
      iex> show_menu?(%{current_user_id: nil, page: "groups", back: true})
      false
      iex> show_menu?(%{current_user_id: "me", page: "write", back: false, without_sidebar: true})
      false
  """
  def show_menu?(%{current_user_id: nil}), do: false
  def show_menu?(%{without_sidebar: true}), do: false
  def show_menu?(%{page: page, back: back}), do: !back or to_string(page) in @top_level_pages

  @doc "LinkLive `opts` marking a dock tab as the current page for screen readers"
  def aria_current(true), do: ["aria-current": "page"]
  def aria_current(_), do: []

  def prepare_assigns(assigns) do
    import Bonfire.UI.Common.Timing

    # NOTE: we need to also set default props this way until we can convert LayoutView to use Surface
    nav_items =
      time_section :lv_default_nav do
        assigns[:nav_items] ||
          case assigns[:nav_items_extension] do
            nil ->
              # nav for all extensions configured in `:ui, :default_nav_extensions`
              if !socket_connected?(assigns), do: Bonfire.UI.Common.NavModule.default_nav()

            true ->
              # show nav for current extension (if any)
              Bonfire.UI.Common.NavModule.default_nav(
                e(assigns[:__context__], :current_extension, nil) ||
                  e(assigns[:__context__], :current_app, nil)
              )

            extension ->
              # show nav for specified extension
              Bonfire.UI.Common.NavModule.default_nav(extension)
          end || []
      end

    assigns
    |> assign_new(:conn, fn -> nil end)
    |> assign_new(:__context__, fn -> %{} end)
    |> assign_new(:smart_input_opts, fn -> %{} end)
    |> assign_new(:to_boundaries, fn -> nil end)
    |> assign_new(:page_title, fn -> nil end)
    |> assign_new(:page, fn -> nil end)
    |> assign_new(:hide_main, fn -> false end)
    |> assign_new(:selected_tab, fn -> nil end)
    # the skeleton and the pre-connect nav match the layout PersistentLive will render
    |> assign_new(:nav_layout, fn -> Bonfire.UI.Common.NavTilesLive.nav_layout(assigns) end)
    |> assign_new(:notification, fn -> nil end)
    |> assign_new(:no_header, fn -> false end)
    |> assign_new(:no_mobile_header, fn -> false end)
    |> assign_new(:hide_mobile_dock, fn -> false end)
    |> assign_new(:page_header_aside, fn -> nil end)
    |> assign_new(:page_header_icon, fn -> nil end)
    |> assign_new(:page_title_context, fn -> nil end)
    |> assign_new(:inner_content, fn -> nil end)
    |> assign_new(:back, fn -> false end)
    |> assign_new(:back_patch, fn -> false end)
    |> assign_new(:extra, fn -> nil end)
    |> assign_new(:object_id, fn -> nil end)
    |> assign_new(:post_id, fn -> nil end)
    |> assign_new(:context_id, fn -> nil end)
    |> assign_new(:reply_to_id, fn -> nil end)
    |> assign_new(:create_object_type, fn -> nil end)
    |> assign_new(:current_app, fn -> nil end)
    |> assign_new(:current_account, fn -> nil end)
    |> assign_new(:current_account_id, fn -> nil end)
    |> assign_new(:current_user, fn -> nil end)
    |> assign_new(:current_user_id, fn -> nil end)
    |> assign_new(:instance_settings, fn -> nil end)
    |> assign_new(:to_circles, fn -> [] end)
    |> assign_new(:showing_within, fn -> nil end)
    |> assign_new(:hide_smart_input_btn, fn -> false end)
    |> assign_new(:without_sidebar, fn -> nil end)
    |> assign_new(:full_width, fn -> false end)
    |> assign_new(:without_secondary_widgets, fn -> false end)
    |> assign_new(:sidebar_widgets, fn -> [] end)
    |> assign_new(:preview_sidebar_widgets, fn -> [] end)
    |> assign_new(:layout_widgets, fn -> [] end)
    |> assign(:nav_items, nav_items)
    |> then(
      &assign(&1,
        dock_active: dock_active(&1),
        show_menu: show_menu?(&1),
        phone_header_only: &1.no_header == :desktop and not is_nil(&1.current_user_id)
      )
    )

    # |> assign_new(:hero, fn -> nil end)
    # |> assign_new(:custom_page_header, fn -> nil end)
    #     fn -> (not is_nil(current_user_id(assigns)) &&
    #         empty?(e(assigns, :sidebar_widgets, :users, :main, nil))) ||
    #        (not is_nil(current_user_id(assigns)) &&
    #           empty?(e(assigns, :sidebar_widgets, :guests, :main, nil)))
    # end)
  end
end
