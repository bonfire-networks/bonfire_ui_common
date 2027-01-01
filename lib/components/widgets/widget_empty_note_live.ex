defmodule Bonfire.UI.Common.WidgetEmptyNoteLive do
  @moduledoc """
  Stands in for a widget with nothing in it yet, in a preview of the page (`preview_empty_widgets` in the context, see `Bonfire.UI.Common.WidgetLive`): its name, when it will show (`empty_note:` in `declare_widget`), and its shape.

  On the page itself such a widget is left out, so a new instance's would look nearly blank. Being a widget's block (`data-role="widget"`), it gets the spacing, headings and dividers of its place.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  prop widget, :map, required: true
end
