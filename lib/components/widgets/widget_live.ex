defmodule Bonfire.UI.Common.WidgetLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop widget, :any, required: true
  prop data, :any, default: nil
  prop extra_data, :any, default: %{}
  prop without_icon, :boolean, default: false
  prop without_label, :boolean, default: false
  prop with_title, :boolean, default: false
  prop with_description, :boolean, default: false
  prop compact, :boolean, default: false
  prop order, :integer, default: nil
  prop is_subwidget, :boolean, default: false

  prop text_class, :css_class,
    required: false,
    default: nil

  prop page, :string, default: nil
  prop parent_id, :string, default: nil
  prop parent_item, :any, default: nil
  prop selected_tab, :any, default: nil
  prop showing_within, :atom, default: :sidebar

  prop wrapper_class, :css_class, default: nil
  prop link_class, :any, default: ""
  # colour comes from `LinkWidgetLive.active_icon_class/1`, so only the size is set here
  prop icon_class, :css_class, required: false, default: "size-5"

  prop skip_badges, :any, default: false

  @doc "Whether sub-widgets can be reordered by dragging."
  prop reorderable, :boolean, default: true
  @doc "Whether to apply the user's saved sub-widget order."
  prop use_saved_order, :boolean, default: true

  @doc "The page, when this widget gets edit mode's tile."
  prop editable, :any, default: nil

  @doc "Renders only edit mode's tile, not the widget's content, for a page that is always editing (eg. a settings page)."
  prop tiles_only, :boolean, default: false
  @doc "The tile's setting at `:instance` scope (the instance's default), else the viewer's own."
  prop scope, :any, default: nil

  def render(assigns) do
    widget =
      widget(assigns[:widget], assigns[:__context__])

    # |> debug("widgg")

    cond do
      widget[:type] == :link ->
        assigns

      module =
          Extend.maybe_module(widget[:module], assigns[:__context__]) ->
        data =
          Map.merge(
            Map.new(assigns[:data] || e(widget, :data, nil) || []),
            Map.new(assigns[:extra_data] || %{})
          )

        assigns
        |> assign(
          widget: Map.merge(widget, %{module: module}),
          data: data
        )

      true ->
        assigns
        |> assign(widget: %{type: :disabled, name: widget[:module]})
    end
    |> render_sface()
  end

  def widget(%{name: :extension, app: app}, _context) do
    Bonfire.Common.ExtensionModule.extension(app)
  end

  def widget(%{name: :current_extension}, context) do
    context[:current_extension]
  end

  def widget(widget, _context) do
    widget
  end

  # logs the unexpected widget, and gives the placeholder the template renders
  def invalid_widget(other) do
    error(other)
    "<!-- invalid widget -->"
  end

  # def get_settings_order() do
  #   Bonfire.Common.Settings.get(
  #     [:ui, :widget_order] ++ (if(@parent_item, do: [Types.maybe_to_atom(@parent_item)], else: [])) ++ [Types.maybe_to_atom(@widget[:page])],
  #     @order,
  #     current_user(@__context__)
  #   )
  # end
end
