defmodule Bonfire.UI.Common.WidgetEmbedLive do
  @moduledoc """
  A widget tile's Embed menu in the instance settings: its snippet (`Widgets.embed_snippet/2`) with theme, width and Copy. Disabled for a widget guests can't see.
  """
  use Bonfire.UI.Common.Web, :stateful_component

  prop widget, :map, required: true

  data theme, :string, default: nil
  data width, :string, default: nil

  def render(assigns) do
    assigns
    |> assign(
      embeddable: Bonfire.UI.Common.Widgets.embeddable(assigns.widget.id) != nil,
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
