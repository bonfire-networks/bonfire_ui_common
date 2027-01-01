defmodule Bonfire.UI.Common.WidgetEmbedLive do
  @moduledoc """
  The code that shows a widget on another site (`Widgets.embed_snippet/2`), with theme, width and Copy, for a widget `Widgets.embeddable/1` has. In the instance settings' list of widgets (`Bonfire.UI.Common.WidgetOptionsLive`).
  """
  use Bonfire.UI.Common.Web, :stateful_component

  prop widget, :map, required: true

  data theme, :string, default: nil
  data width, :string, default: nil

  def render(assigns) do
    assigns
    |> assign(
      snippet:
        Bonfire.UI.Common.Widgets.embed_snippet(assigns.widget.id,
          theme: assigns[:theme],
          width: assigns[:width]
        ),
      origins_unset: Bonfire.UI.Common.EmbedOrigins.frame_ancestors() == "'self'"
    )
    |> render_sface()
  end

  def handle_event("options", params, socket) do
    {:noreply, assign(socket, theme: params["theme"], width: params["width"])}
  end
end
