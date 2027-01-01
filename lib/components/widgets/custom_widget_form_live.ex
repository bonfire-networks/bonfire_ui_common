defmodule Bonfire.UI.Common.CustomWidgetFormLive do
  @moduledoc "The form where an admin writes or edits a custom widget (see `Bonfire.UI.Common.Widgets.save_custom/3`)."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "Unique on the page, as a form can show for each custom widget."
  prop id, :string, required: true

  @doc "The widget to edit, from its `custom` in `Bonfire.UI.Common.Widgets.registry/0`; nil for a new one."
  prop custom, :map, default: nil

  @doc "For a new one: the area to add it to once saved, which then offers only the widths that fit there."
  prop area, :atom, default: nil

  prop class, :css_class

  @doc """
  The widths to choose from, only those that fit in `area` when there is one.

      iex> Bonfire.UI.Common.CustomWidgetFormLive.widths(:sidebar) |> Keyword.keys()
      [:any, :narrow]

      iex> Bonfire.UI.Common.CustomWidgetFormLive.widths(nil) |> Keyword.keys()
      [:any, :wide, :narrow]
  """
  def widths(:main), do: Keyword.delete(widths(nil), :narrow)
  def widths(:sidebar), do: Keyword.delete(widths(nil), :wide)

  def widths(_),
    do: [
      any: l("Main area or sidebar"),
      wide: l("Main area only"),
      narrow: l("Sidebar only")
    ]
end
