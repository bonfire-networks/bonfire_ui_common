defmodule Bonfire.UI.Common.WidgetLayoutLive do
  @moduledoc """
  The layout setting any widget can offer: its items as a carousel, or one under the other. A widget offers it with `settings: Bonfire.UI.Common.WidgetLayoutLive` in `declare_widget`, defines `layout/1` with its own default, and branches on it in its template:

      declare_widget(l("Spotlight"), id: :instance_pinned, settings: Bonfire.UI.Common.WidgetLayoutLive)

      def layout(context), do: Bonfire.UI.Common.WidgetLayoutLive.layout(__MODULE__, context, "carousel")

  Each widget keeps its own choice under `[<widget module>, :layout]`: a member's, else the instance's default.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  prop id, :string, default: "widget-layout"
  prop scope, :any, default: nil

  @doc "The widget whose layout this sets."
  prop widget_module, :atom, required: true

  data options, :list, default: []
  data layout, :string, default: nil

  def render(assigns) do
    scoped = Bonfire.Common.Settings.LiveHandler.scoped(assigns.scope, assigns[:__context__])

    assigns
    |> assign(
      options: options(),
      layout: widget_layout(assigns.widget_module, scoped)
    )
    |> render_sface()
  end

  @doc "The layout `widget_module` shows for `context`: `\"stacked\"` (one under the other) or `\"carousel\"`, else the widget's `default`."
  def layout(widget_module, context, default \\ "carousel") do
    case Bonfire.Common.Settings.get([widget_module, :layout], default, context) do
      layout when layout in ["stacked", :stacked] -> "stacked"
      layout when layout in ["carousel", :carousel] -> "carousel"
      _ -> default
    end
  end

  @doc "The name of the layout the widget shows, for edit mode's tile: the viewer's, or with `:instance` the instance's default."
  def current_label(context, scope, widget_module) do
    layout =
      widget_layout(
        widget_module,
        Bonfire.Common.Settings.LiveHandler.scoped(scope, context[:__context__] || context)
      )

    Enum.find_value(options(), fn {value, name} -> value == layout && name end)
  end

  # the widget's own `layout/1` knows its default
  defp widget_layout(widget_module, context) do
    Utils.maybe_apply(widget_module, :layout, [context],
      fallback_fun: fn context -> layout(widget_module, context) end
    )
  end

  defp options, do: [{"carousel", l("Carousel")}, {"stacked", l("One under the other")}]
end
