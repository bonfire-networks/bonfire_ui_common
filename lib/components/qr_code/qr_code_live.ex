defmodule Bonfire.UI.Common.QRCodeLive do
  @moduledoc "The content of the window that `Bonfire.UI.Common.QRLinkLive` opens: a link's QR code, and a link to download the image."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "The link the code opens, for the image's description"
  prop url, :string, required: true

  @doc "The signed address of the image (`Bonfire.UI.Common.QRCodeController.path/1`)"
  prop src, :string, required: true

  @doc "Whether to say that the link doesn't let people join (see `Bonfire.UI.Common.QRLinkLive`)"
  prop closed, :boolean, default: false
end
