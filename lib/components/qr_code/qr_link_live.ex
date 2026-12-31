defmodule Bonfire.UI.Common.QRLinkLive do
  @moduledoc """
  A "QR code" item for a link, for a dropdown menu (the content of an `<li>`) or, with `icon_only`, a button. It opens a window with the code (`Bonfire.UI.Common.QRCodeLive`).

  Someone signed in gets only a button, which opens the page's shared modal. A visitor has no LiveView socket, so the window is in their page, closed. In both cases the code is only made when the window opens. Renders nothing without a `url`, or when `eqrcode` (an optional dependency) is missing.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  alias Bonfire.UI.Common.QRCodeController
  alias Phoenix.LiveView.JS

  prop id, :string, required: true

  @doc "The link, or a path on this instance"
  prop url, :string, required: true

  @doc "`:share` for a link that opens a page, `:invite` for one that lets people join"
  prop kind, :atom, default: :share, values: [:share, :invite]

  @doc "Whether what the link opens can't be freely joined (a closed group or event), which the window then says"
  prop closed, :boolean, default: false

  @doc "The name of the icon to draw in the middle of the code, if any (see `Bonfire.UI.Common.ObjectIcon.name/2`)"
  prop icon, :string, default: nil

  @doc "Shows only the item's own icon, with the text for screen readers"
  prop icon_only, :boolean, default: false

  prop class, :css_class,
    default: "flex items-center gap-3 w-full text-sm text-left text-base-content"

  prop icon_class, :css_class, default: "size-4 shrink-0 text-muted"

  def item_text(:invite), do: l("Invite with QR code")
  def item_text(_share), do: l("Share QR code")

  def title(:invite), do: l("Scan to join")
  def title(_share), do: l("Scan to open this page")

  defp show?(url), do: is_binary(url) and url != "" and Bonfire.Common.QRCode.available?()

  defp open_js(url, icon, kind, closed) do
    JS.push_focus()
    |> JS.push("Bonfire.UI.Common.QRCodeLive:open",
      value: %{url: url, src: QRCodeController.path(url, icon), kind: kind, closed: closed}
    )
  end
end
