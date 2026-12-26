defmodule Bonfire.UI.Common.ComposerConnectionLive do
  @moduledoc "The line in a composer that says its connection is lost, or that it is back but the composer isn't ready yet. Its hook also turns Post off until then, for the composer it is in only: one inside a page reconnects separately from the main one."
  use Bonfire.UI.Common.Web, :stateless_component

  prop composer_dom_id, :any, default: nil

  @doc "Whether what was written comes back after a reconnect, so that the line only promises what is true"
  prop text_kept, :boolean, default: false
end
