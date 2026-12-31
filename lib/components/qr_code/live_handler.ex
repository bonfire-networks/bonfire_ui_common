defmodule Bonfire.UI.Common.QRCodeLive.LiveHandler do
  use Bonfire.UI.Common.Web, :live_handler

  alias Bonfire.UI.Common.QRCodeLive
  alias Bonfire.UI.Common.QRLinkLive
  alias Bonfire.UI.Common.ReusableModalLive

  # `src` comes signed from the page: signing `url` here would make codes for any link a client sends
  def handle_event("open", %{"url" => url, "src" => src} = params, socket) do
    ReusableModalLive.set(
      [
        show: true,
        title_text: QRLinkLive.title(if params["kind"] == "invite", do: :invite, else: :share),
        no_actions: true,
        modal_assigns: [
          modal_component: QRCodeLive,
          url: url,
          src: src,
          closed: params["closed"] == true
        ]
      ],
      ReusableModalLive.modal_id(assigns(socket))
    )

    {:noreply, socket}
  end
end
