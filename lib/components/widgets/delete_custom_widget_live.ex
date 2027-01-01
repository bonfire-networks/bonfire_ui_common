defmodule Bonfire.UI.Common.DeleteCustomWidgetLive do
  @moduledoc "The second press of deleting a custom widget: what goes with it, and the button that does it. Folded in the widget's options (`Bonfire.UI.Common.WidgetOptionsLive`), and in a dialog of its own from the Add sheet (`Bonfire.UI.Common.CustomWidgetActionsLive`)."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "Unique on the page."
  prop id, :string, required: true

  @doc "A widget with a `custom`, from `Bonfire.UI.Common.Widgets.offered/3`."
  prop widget, :map, required: true

  @doc "The id of the list that gets the focus once it is deleted."
  prop list_id, :string, required: true

  prop class, :css_class, default: nil
end
