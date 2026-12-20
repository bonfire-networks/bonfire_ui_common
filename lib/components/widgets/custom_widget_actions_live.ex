defmodule Bonfire.UI.Common.CustomWidgetActionsLive do
  @moduledoc "Edit and Delete for a custom widget, on its tile and its Add card. Instance settings only: custom widgets are the instance's."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "Unique on the page, as a widget can have a tile and a card."
  prop id, :string, required: true

  @doc "A widget with a `custom`, from `Bonfire.UI.Common.Widgets.offered/3`."
  prop widget, :map, required: true
end
