defmodule Bonfire.UI.Common.WidgetRowsLive do
  @moduledoc """
  A page's widgets as a compact list per area, in settings and when setting up an instance: each its name and what it is, with Remove and a handle to move it by dragging or with the arrow keys. "Add" ends each list, and what was just removed can be put back from the place it had.

  With `with_options`, as in settings (`Bonfire.UI.Common.SettingsWidgetsLive`), "…" takes the place of Remove and opens all that can be done with the widget (`Bonfire.UI.Common.WidgetOptionsLive`), and an admin can write widgets of their own from the instance's Add sheets. Each row then starts with a small sketch of the widget too. Setting up an instance has only Remove, so it keeps the row for it.

  `Bonfire.UI.Common.Widgets.LiveHandler.assign_settings_page/4` sets up `widgets` and handles the edits.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  alias Bonfire.UI.Common.Widgets
  alias Bonfire.UI.Common.WidgetsLive

  @doc "The page whose widgets these are, eg. `Bonfire.Web.Views.HomeLive`."
  prop place, :atom, required: true

  @doc "The view's `widgets_editing`, from `Bonfire.UI.Common.Widgets.LiveHandler.assign_settings_page/4`."
  prop widgets, :map, default: %{}

  @doc "What the list is called when the page has a single area, which then has no heading."
  prop label, :string, default: nil

  @doc "Whether each widget has all its options rather than only Remove."
  prop with_options, :boolean, default: false

  @doc "`:instance` for the instance's widgets, else the viewer's own. Only for `with_options`."
  prop scope, :any, default: nil

  prop class, :css_class, default: nil

  data areas, :list, default: []

  def render(assigns) do
    assigns
    # the main area first, whatever order the flavour's config lists them in
    |> assign(areas: Enum.sort_by(Widgets.areas(assigns.place), &(&1 != :main)))
    |> render_sface()
  end

  @doc """
  An area's rows: its widgets, with `{:removed, widget}` where the one just removed was (`Bonfire.UI.Common.Widgets.LiveHandler` notes the area and the widget it came after).

      iex> Bonfire.UI.Common.WidgetRowsLive.rows([%{id: :a}, %{id: :b}], :main, nil)
      [%{id: :a}, %{id: :b}]

      iex> Bonfire.UI.Common.WidgetRowsLive.rows([%{id: :a}, %{id: :b}], :main, %{id: :c, area: :main, after: :a})
      [%{id: :a}, {:removed, %{id: :c, area: :main, after: :a}}, %{id: :b}]

      iex> Bonfire.UI.Common.WidgetRowsLive.rows([%{id: :a}], :main, %{id: :c, area: :main, after: nil})
      [{:removed, %{id: :c, area: :main, after: nil}}, %{id: :a}]

      iex> Bonfire.UI.Common.WidgetRowsLive.rows([%{id: :a}], :main, %{id: :c, area: :sidebar, after: nil})
      [%{id: :a}]
  """
  def rows(widgets, area, %{area: area} = removed) do
    # none is found when it was first
    index = Enum.find_index(widgets, &(&1.id == removed[:after]))
    List.insert_at(widgets, if(index, do: index + 1, else: 0), {:removed, removed})
  end

  def rows(widgets, _area, _removed), do: widgets

  defp setting(widget, true, scope, context),
    do: Bonfire.UI.Common.WidgetSettingFormLive.current_label(widget, context, scope)

  defp setting(_widget, _without_options, _scope, _context), do: nil

  # the area's order key, which the edit events match the list by
  defp list_id(place, area), do: to_string(Widgets.order_key({place, area}))

  # from `Widgets.place_assigns/4`
  defp area_widgets(widgets, :main), do: e(widgets, :main_widgets, [])
  defp area_widgets(widgets, :sidebar), do: e(widgets, :sidebar_widgets, :users, :secondary, [])
  defp area_widgets(_widgets, _area), do: []

  defp area_title(:main), do: l("Main area")
  defp area_title(:sidebar), do: l("Sidebar")
  defp area_title(area), do: to_string(area)

  defp area_label([_only], area, label), do: label || area_title(area)
  defp area_label(_areas, area, _label), do: area_title(area)

  defp add_title([_only], _area), do: l("Add a widget")
  defp add_title(_areas, :main), do: l("Add to main area")
  defp add_title(_areas, _area), do: l("Add to sidebar")
end
