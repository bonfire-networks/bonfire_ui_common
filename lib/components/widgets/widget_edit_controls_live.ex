defmodule Bonfire.UI.Common.WidgetEditControlsLive do
  @moduledoc """
  Edit mode's tile, standing in for a widget: its name, its setting (`settings:` in `declare_widget`), a drag handle and Remove, over a sketch of its shape. Shown only in edit mode (`widgets-editing`).
  """
  use Bonfire.UI.Common.Web, :stateless_component

  prop widget, :map, required: true
  prop parent_id, :string, default: nil

  data settings_id, :string, default: nil
  data setting_label, :string, default: nil

  def render(assigns) do
    assigns
    |> assign(
      settings_id: "#{assigns.parent_id}-#{assigns.widget.id}-settings",
      setting_label:
        Bonfire.UI.Common.WidgetSettingFormLive.current_label(
          assigns.widget,
          assigns[:__context__],
          nil
        )
    )
    |> render_sface()
  end
end
