defmodule Bonfire.UI.Common.WidgetThumbnailLive do
  @moduledoc "A widget in a list to choose from (`Bonfire.UI.Common.WidgetRowsLive`): a thumbnail of its shape, its name and what it is."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "From `Bonfire.UI.Common.Widgets.offered/3`."
  prop widget, :map, required: true

  @doc "What its own setting is set to, eg. \"Carousel\"."
  prop setting, :string, default: nil

  @doc "Whether to draw the sketch of its shape."
  prop sketch, :boolean, default: true
end
