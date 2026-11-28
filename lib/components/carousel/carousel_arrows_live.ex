defmodule Bonfire.UI.Common.CarouselArrowsLive do
  @moduledoc "Previous and next buttons for a `CarouselLive` track, in the widget's header on every width: guests get no dots, so the arrows show there is more. Plain data attributes handled by a delegated listener in scroll.js, not `JS.dispatch`, so they work on static guest pages without a LiveView socket."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "The `CarouselLive` track's DOM id"
  prop track, :string, required: true

  @doc "How many cards it has: no arrows for one"
  prop count, :integer, default: 0
end
