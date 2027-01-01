defmodule Bonfire.UI.Common.WidgetSettingFormLive do
  @moduledoc "A widget's own setting (`settings:` in `declare_widget`, eg. its layout or its feed) in a form that saves each change. Shown by edit mode's tile and by the settings' list of widgets."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "Unique on the page."
  prop id, :string, required: true

  @doc "A widget with `settings`, from `Bonfire.UI.Common.Widgets.offered/3`."
  prop widget, :map, required: true

  @doc "`:instance` for the instance's default, else the viewer's own."
  prop scope, :any, default: nil

  @doc "What a widget's setting is set to, eg. \"Carousel\"; nil without a setting, or one that doesn't say."
  def current_label(widget, context, scope) do
    module = widget[:settings]

    cond do
      !module or !Code.ensure_loaded?(module) ->
        nil

      # a setting shared by several widgets needs to know which one
      function_exported?(module, :current_label, 3) ->
        module.current_label(context, scope, widget[:module])

      function_exported?(module, :current_label, 2) ->
        module.current_label(context, scope)

      true ->
        nil
    end
  end
end
