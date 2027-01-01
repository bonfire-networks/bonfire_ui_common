defmodule Bonfire.UI.Common.CustomWidgetActionsLive do
  @moduledoc "Edit and Delete for a custom widget, beside it in the Add sheet, for one that isn't on the page (one that is has them in `Bonfire.UI.Common.WidgetOptionsLive`). Instance settings only: custom widgets are the instance's."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "Unique on the page, as every area has its own Add sheet."
  prop id, :string, required: true

  @doc "A widget with a `custom`, from `Bonfire.UI.Common.Widgets.offered/3`."
  prop widget, :map, required: true

  @doc "The id of the area's list, which gets the focus once the widget is deleted."
  prop list_id, :string, required: true
end
