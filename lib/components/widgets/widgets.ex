defmodule Bonfire.UI.Common.Widgets do
  @moduledoc """
  Every widget places can offer: the ones extensions declare (`declare_widget`, see `Bonfire.UI.Common.WidgetModule`), and the custom ones admins write in instance settings.

  A custom widget is stored at instance scope under `[Bonfire.UI.Common.Widgets, :custom, slug]` as `%{title:, text:, width:}`, and offered as `custom_<slug>`, rendered as markdown by `Bonfire.UI.Common.WidgetTextLive`. One without text isn't offered. The slug is generated, so renaming a widget keeps its place and its embeds.
  """
  use Bonfire.Common.Utils

  alias Bonfire.Common.Config
  alias Bonfire.Common.Settings
  alias Bonfire.Common.Types
  alias Bonfire.UI.Common.WidgetModule
  alias Bonfire.UI.Common.WidgetsLive

  # declared so a title like "rules" stays text: undeclared values that name an existing atom or a number are saved as one
  Settings.declare_key([Bonfire.UI.Common.Widgets, :custom, :*, :title],
    category: :look_widgets,
    name: l("Title"),
    scopes: [:instance],
    type: :string
  )

  Settings.declare_key([Bonfire.UI.Common.Widgets, :custom, :*, :text],
    category: :look_widgets,
    name: l("Text"),
    scopes: [:instance],
    type: :markdown
  )

  Settings.declare_key([Bonfire.UI.Common.Widgets, :custom, :*, :width],
    category: :look_widgets,
    name: l("Width"),
    scopes: [:instance],
    type: {:enum, [:any, :wide, :narrow]}
  )

  @doc """
  The widgets a place shows, in order, as the `%{module, data, type}` maps `Bonfire.UI.Common.WidgetsLive` renders (with their `id`).

  A place is `{PlaceModule, key}`, eg. `{Bonfire.Web.Views.DashboardLive, :main}`. See `offered/2`.
  """
  def for_place(place, context) do
    place
    |> offered(context)
    |> Enum.filter(& &1.included)
  end

  @doc """
  A page's widget assigns (main area and sidebar, eg. the dashboard), at mount and after each edit mode change: `main_widgets`, `sidebar_widgets`, `editable_widgets` (the page, for a signed-in viewer), `widgets_addable` (by area) and `widgets_removed` (for Undo).

  With `scope: :instance`, the instance's defaults, for its settings (see `offered/3`). With `for_guests: true`, the widgets guests can see, for a guest page's settings (eg. the homepage): `user` still edits them.
  """
  def place_assigns(place_module, user, removed \\ nil, opts \\ []) do
    editable = if user, do: place_module
    viewer = if opts[:for_guests], do: nil, else: user
    opts = Keyword.take(opts, [:scope])
    main = offered({place_module, :main}, viewer, opts)
    sidebar = offered({place_module, :sidebar}, viewer, opts)
    addable = if editable, do: addable_by_area(main ++ sidebar), else: %{}

    [
      main_widgets: Enum.filter(main, & &1.included),
      sidebar_widgets: [
        users: [secondary: Enum.filter(sidebar, & &1.included)],
        order_key: order_key({place_module, :sidebar}),
        editable: editable,
        addable: addable[:sidebar] || []
      ],
      editable_widgets: editable,
      widgets_addable: addable,
      widgets_removed: removed
    ]
  end

  defp addable_by_area(offered) do
    hidden = Enum.reject(offered, & &1.included)

    Map.new([:main, :sidebar], fn area ->
      {area, Enum.filter(hidden, &(area in [&1.area, &1.move_to]))}
    end)
  end

  @doc """
  Every widget a place can have, in order, each with whether it's `included`:

  - the flavour's defaults come first, in their order (`config <app>, PlaceModule, widgets: [key: [id or {id, props}]]`), then every other widget that fits
  - a page's areas are the keys its flavour config lists (`:main` when it lists none), and a widget sits in exactly one of them: the saved `[PlaceModule, :area, id]`, else the area whose flavour list names it, else the first area its `width` allows (`:wide` is the main area only, `:narrow` a sidebar only, `:any` either)
  - a widget fits when its extension is enabled, it's not `current_user_required` with no viewer, and it has an area on the page; it's offered in that area only
  - it's included when `[PlaceModule, :include, id]` says so, defaulting to whether the flavour lists it in any area of the page, so the instance's choice beats the flavour's and a person's beats the instance's (guests get the instance's)
  - a saved order (`[:ui, :widget_order, order_key(place)]`) beats the default order

  With `scope: :instance`, includes and order are the instance's own values (for its settings), whoever is viewing. The viewer still decides what fits: pass `nil` to list what guests can see.
  """
  def offered({place_module, key} = place, context, opts \\ []) do
    user = current_user(context)

    opts =
      cond do
        opts[:scope] == :instance -> :instance
        user -> [current_user: user]
        true -> :instance
      end

    areas = areas(place_module)
    defaults = default_entries(place)
    default_ids = Enum.map(defaults, &elem(&1, 0))

    # what each area's flavour list names, so a widget moved to another area keeps the props and the on-by-default it was listed with
    listed_in = Map.new(areas, fn area -> {area, default_entries({place_module, area})} end)
    listed_ids = listed_in |> Map.values() |> Enum.concat() |> Enum.map(&elem(&1, 0))

    {listed, others} =
      registry()
      |> Enum.filter(&fits?(&1, user, context))
      |> Enum.filter(&(area_of(&1, place_module, areas, listed_in, opts) == key))
      |> Enum.split_with(&(&1.id in default_ids))

    listed = Enum.sort_by(listed, &Enum.find_index(default_ids, fn id -> id == &1.id end))

    (listed ++ others)
    |> Enum.map(fn widget ->
      %{
        id: widget.id,
        name: widget.name,
        description: widget[:description],
        # when it will show, for a preview where it's still empty
        empty_note: widget[:empty_note],
        # a component for the widget's own choice, eg. its feed
        settings: widget[:settings],
        skeleton: widget[:skeleton],
        module: widget.module,
        type: widget.type,
        order_id: widget[:order_id],
        # what an admin wrote, for its edit form
        custom: widget[:custom],
        data:
          Keyword.merge(
            List.wrap(widget.props),
            # this area's own props first. Not `defaults[id]`, as a custom widget's id can be a string
            listed_props([defaults | Map.values(listed_in)], widget.id)
          ),
        area: key,
        # the area it moves to, for a widget that fits more than one
        move_to: if(widget.width == :any, do: other_area(key, areas)),
        # whether it's shown when nobody has chosen: the flavour lists it in any area of the page, or the widget says so for this place and viewer
        default: widget.id in listed_ids or included_by_default?(widget.module, place, user),
        included:
          saved_choice(
            [place_module, :include],
            widget,
            widget.id in listed_ids or included_by_default?(widget.module, place, user),
            opts
          ) != false
      }
    end)
    |> WidgetsLive.sort_by_saved_order(
      WidgetsLive.saved_order(:widget_order, order_key(place), opts),
      &WidgetsLive.order_key/1
    )
    |> Enum.map(&elem(&1, 0))
  end

  @doc "Every widget a page can have, across its areas, for the viewer. See `offered/3`."
  def offered_on_page(place_module, context, opts \\ []) do
    place_module
    |> areas()
    |> Enum.flat_map(&offered({place_module, &1}, context, opts))
  end

  @doc """
  Widgets in the order a drop left them: `order` is the `Draggable` hook's `target_order`, matched by `key_fun`.

  The page doesn't know about hidden widgets, so `order` doesn't name them: each stays right after the widget it followed (or first, if it followed none), so that showing it again puts it back there.

      iex> Bonfire.UI.Common.Widgets.sort_dropped(["a", "hidden", "b", "c"], ["a", "c", "b"], & &1)
      ["a", "hidden", "c", "b"]

      iex> Bonfire.UI.Common.Widgets.sort_dropped(["hidden", "a", "b"], ["b", "a"], & &1)
      ["hidden", "b", "a"]
  """
  def sort_dropped(widgets, order, key_fun) do
    {positioned, _last} =
      Enum.map_reduce(widgets, -1, fn widget, previous ->
        position = Enum.find_index(order, &(&1 == key_fun.(widget))) || previous
        {{widget, position}, position}
      end)

    positioned
    |> Enum.sort_by(&elem(&1, 1))
    |> Enum.map(&elem(&1, 0))
  end

  @doc "Saves a place's order, hidden widgets included so they keep their place."
  def save_order(place, widgets, opts) do
    Bonfire.Common.Settings.LiveHandler.save_widget_order(
      order_key(place),
      Enum.map(widgets, &WidgetsLive.order_key/1),
      opts
    )
  end

  @doc "The key a place's saved order is under, eg. `:dashboard_main_widgets` for `{DashboardLive, :main}`."
  def order_key({place_module, key}) do
    name =
      place_module
      |> Module.split()
      |> List.last()
      |> String.replace_suffix("Live", "")
      |> Macro.underscore()

    # an atom for the pages whose order is a declared setting, else a string
    Types.maybe_to_atom("#{name}_#{key}_widgets")
  end

  # the flavour's widgets for a place, as `{id, props}`
  defp default_entries({place_module, key}) do
    Config.get([place_module, :widgets], [])
    |> ed(key, [])
    |> List.wrap()
    |> Enum.map(fn
      {id, props} -> {Types.maybe_to_atom(id), List.wrap(props)}
      id -> {Types.maybe_to_atom(id), []}
    end)
  end

  defp fits?(widget, user, context) do
    (not widget.current_user_required or not is_nil(user)) and
      Bonfire.Common.Extend.module_enabled?(widget.module, if(user, do: context, else: []))
  end

  @doc "The areas of a page: the keys its flavour lists widgets under (`[:main]` when it lists none), eg. `[:main, :sidebar]`."
  def areas(place_module) do
    case Config.get([place_module, :widgets], []) do
      widgets when is_list(widgets) or is_map(widgets) ->
        case Enum.map(widgets, &elem(&1, 0)) do
          [] -> [:main]
          areas -> areas
        end

      _ ->
        [:main]
    end
  end

  # the one area of the page a widget sits in, or nil when none of them takes its width
  defp area_of(widget, place_module, areas, listed_in, opts) do
    case Enum.filter(areas, &allows?(widget.width, &1)) do
      [] ->
        nil

      [only] ->
        only

      allowed ->
        saved = saved_choice([place_module, :area], widget, nil, opts)

        Enum.find(allowed, &(to_string(&1) == to_string(saved))) ||
          Enum.find(allowed, &List.keymember?(listed_in[&1], widget.id, 0)) ||
          hd(allowed)
    end
  end

  # a custom widget's id is a string, but may have been saved as an atom
  defp saved_choice(keys, %{custom: %{}, id: id}, default, opts) do
    saved = Map.new(Settings.get(keys, nil, opts) || [], fn {k, v} -> {to_string(k), v} end)

    with nil <- Map.get(saved, to_string(id)) do
      default
    end
  end

  defp saved_choice(keys, widget, default, opts),
    do: Settings.get(keys ++ [widget.id], default, opts)

  defp allows?(:wide, area), do: not sidebar?(area)
  defp allows?(:narrow, area), do: sidebar?(area)
  defp allows?(_any, _area), do: true

  # where a widget that fits either goes when moved: a sidebar from the main area, and the main area from a sidebar
  defp other_area(area, areas), do: Enum.find(areas, &(sidebar?(&1) != sidebar?(area)))

  defp listed_props(lists, id),
    do:
      Enum.find_value(
        lists,
        [],
        &(List.keyfind(&1, id, 0, {nil, nil}) |> elem(1))
      )

  defp sidebar?(key), do: String.contains?(to_string(key), "sidebar")

  # a widget can be on by default for a place and viewer beyond its flavour's list, with `included_by_default?(place, viewer)`
  defp included_by_default?(module, place, user) do
    Code.ensure_loaded?(module) and function_exported?(module, :included_by_default?, 2) and
      module.included_by_default?(place, user) == true
  end

  @doc "The widget `id` (an atom or string) as `Bonfire.UI.Common.WidgetsLive` renders it, for embedding on other sites: only one declared `embeddable` that guests can see, else nil."
  def embeddable(id) do
    id = to_string(id)

    case Enum.find(registry(), &(to_string(&1.id) == id)) do
      %{embeddable: true} = widget -> if fits?(widget, nil, []), do: entry(widget)
      _ -> nil
    end
  end

  @doc "The declared widgets with these `ids`, in that order, as `Bonfire.UI.Common.WidgetsLive` renders them, for guests: one that isn't declared, is disabled or needs a signed-in user is left out."
  def by_ids(ids) do
    registry = registry()

    for id <- ids,
        widget = Enum.find(registry, &(&1.id == id)),
        fits?(widget, nil, []),
        do: entry(widget)
  end

  defp entry(widget) do
    %{
      id: widget.id,
      name: widget.name,
      module: widget.module,
      type: widget.type,
      order_id: widget[:order_id],
      data: List.wrap(widget.props)
    }
  end

  @doc """
  The cache tag of a widget's embed, which is also the path its copies are saved under, one per query string.

      iex> Bonfire.UI.Common.Widgets.embed_tag(:instance_pinned)
      "embed/widget/instance_pinned"
  """
  def embed_tag(id), do: "embed/widget/#{id}"

  @doc """
  The `widget_embed.js` tag that shows widget `id` on another site; `opts` become `data-*` attributes, empty ones left out.

      iex> Bonfire.UI.Common.Widgets.embed_snippet(:instance_pinned, theme: "dark", width: "", base_url: "https://x.social")
      ~s(<script src="https://x.social/js/widget_embed.js" data-widget="instance_pinned" data-theme="dark" async></script>)
  """
  def embed_snippet(id, opts \\ []) do
    {base_url, opts} = Keyword.pop_lazy(opts, :base_url, &Bonfire.Common.URIs.base_url/0)

    attrs =
      for {key, value} <- [widget: id] ++ opts,
          value not in [nil, ""],
          do:
            ~s( data-#{key}="#{value |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()}")

    ~s(<script src="#{base_url}/js/widget_embed.js"#{attrs} async></script>)
  end

  @doc "Purges every saved copy of a widget's embed: the ones on disk right away, and any proxy or CDN's in the background (see `Bonfire.Common.Cache.HTTPPurge`)."
  def bust_embed(id) do
    tags = [embed_tag(id)]
    Bonfire.UI.Common.Cache.HTTPPurge.StaticGenerator.bust_tags(tags)

    for adapter <- Bonfire.Common.Cache.HTTPPurge.adapters(),
        adapter != Bonfire.UI.Common.Cache.HTTPPurge.StaticGenerator do
      Task.start(fn -> adapter.bust_tags(tags) end)
    end

    :ok
  end

  @doc "Every widget, declared and custom, as `declared_widget/0` maps."
  def registry do
    declared() ++ custom()
  end

  @doc "The widgets extensions declare."
  def declared, do: Enum.reject(WidgetModule.widgets(), &is_nil/1)

  @doc "The custom widgets admins wrote, leaving out any without text. Instance settings are mirrored into config, so they're read from there."
  def custom do
    case Config.get([__MODULE__, :custom], nil) do
      stored when is_map(stored) or is_list(stored) ->
        Enum.flat_map(stored, fn {slug, widget} -> List.wrap(custom_widget(slug, widget)) end)

      _ ->
        []
    end
  end

  @doc "Saves a custom widget's `%{title:, text:, width:}` at instance scope: a new one when `slug` is nil. `opts` are `Settings.put/3`'s, which refuses anyone but an admin."
  def save_custom(slug, attrs, opts) do
    slug = slug || new_custom_slug()

    with {:ok, settings} <- Settings.put([__MODULE__, :custom, slug], attrs, opts) do
      bust_embed("custom_#{slug}")
      {:ok, settings}
    end
  end

  @doc "A slug for a new custom widget. Never made an atom: it would be a string again after a restart, and `Settings.delete/2` needs the key as stored."
  def new_custom_slug, do: Base.encode16(:crypto.strong_rand_bytes(6), case: :lower)

  @doc "Deletes a custom widget, so every place and embed loses it."
  def delete_custom(slug, opts) do
    with {:ok, settings} <- Settings.delete([__MODULE__, :custom, slug], opts) do
      bust_embed("custom_#{slug}")
      {:ok, settings}
    end
  end

  @doc "A custom widget's id: a string, unless an atom of that name exists (as for the ids of widgets a flavour lists)."
  def custom_id(slug), do: Types.maybe_to_atom("custom_#{slug}")

  # titles and texts saved before their keys were declared may be atoms or numbers
  defp stored_text(value), do: value |> Types.maybe_to_string() |> Enums.filter_empty(nil)

  @doc """
  What a custom widget is called in lists: its title, else the start of its text.

      iex> Bonfire.UI.Common.Widgets.custom_name("Start here", "Read **the guide**")
      "Start here"

      iex> Bonfire.UI.Common.Widgets.custom_name(nil, "Read **the guide**\\n\\nThen say hello")
      "Read the guide"
  """
  def custom_name(title, text) do
    with nil <- title,
         # the start is enough, as this runs wherever widgets are listed
         plain when is_binary(plain) <-
           text |> String.slice(0, 300) |> Text.markdown_to_text(),
         [line | _] <- String.split(plain, "\n", trim: true) do
      Text.truncate(line, 60, "…")
    else
      title when is_binary(title) -> title
      # eg. only an image
      _ -> l("Custom widget")
    end
  end

  defp custom_widget(slug, stored) do
    case stored_text(ed(stored, :text, nil)) do
      text when is_binary(text) ->
        title = stored_text(ed(stored, :title, nil))
        id = custom_id(slug)

        width =
          case to_string(ed(stored, :width, nil)) do
            "wide" -> :wide
            "narrow" -> :narrow
            _ -> :any
          end

        %{
          id: id,
          # saved orders key on this, as every custom widget is the same component
          order_id: id,
          name: custom_name(title, text),
          custom: %{slug: slug, title: title, text: text, width: width},
          icon: nil,
          description: nil,
          width: width,
          current_user_required: false,
          embeddable: true,
          props: [widget_title: title, text: text],
          module: Bonfire.UI.Common.WidgetTextLive,
          app: :bonfire_ui_common,
          type: Surface.Component
        }

      _ ->
        nil
    end
  end
end
