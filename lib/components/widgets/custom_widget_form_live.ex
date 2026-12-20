defmodule Bonfire.UI.Common.CustomWidgetFormLive do
  @moduledoc "The form where an admin writes or edits a custom widget (see `Bonfire.UI.Common.Widgets.save_custom/3`)."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "Unique on the page, as a form can show for each custom widget."
  prop id, :string, required: true

  @doc "The widget to edit, from its `custom` in `Bonfire.UI.Common.Widgets.registry/0`; nil for a new one."
  prop custom, :map, default: nil

  prop class, :css_class
end
