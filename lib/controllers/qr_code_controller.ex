defmodule Bonfire.UI.Common.QRCodeController do
  @moduledoc "Serves the QR code of a link as an SVG, for the `<img>` in `Bonfire.UI.Common.QRCodeLive`. A public route, so it only answers for links the app signed itself: anyone could otherwise use the instance to make codes for links of their own."
  use Bonfire.UI.Common.Web, :controller

  alias Bonfire.Common.Crypto
  alias Bonfire.Common.QRCode
  alias Bonfire.UI.Common.ObjectIcon

  @purpose "qr"

  # the size a downloaded image opens at. The page sets its own size for the one it shows.
  @width 1024

  @doc "The signed address of the image for a link, with the icon of that name in the middle, if any (see `Bonfire.UI.Common.ObjectIcon`)."
  def path(url, icon \\ nil) when is_binary(url) do
    # signed as one, as an icon's name has no spaces
    signed = "#{icon} #{url}"
    "/qr/#{Base.url_encode64(signed, padding: false)}/#{Crypto.sign(@purpose, signed)}"
  end

  def show(conn, %{"url" => encoded, "sig" => sig}) do
    with {:ok, signed} <- Base.url_decode64(encoded, padding: false),
         true <- Crypto.valid_signature?(@purpose, signed, sig),
         [icon, url] <- String.split(signed, " ", parts: 2),
         svg when is_binary(svg) <- QRCode.svg(url, width: @width, icon: ObjectIcon.svg(icon)) do
      conn
      |> put_resp_content_type("image/svg+xml")
      # an invite link is a secret, so only the browser may keep its code, not a CDN or the static cache
      |> put_resp_header("cache-control", "private, max-age=86400")
      |> send_resp(200, svg)
    else
      _ -> send_resp(conn, 404, "")
    end
  end
end
