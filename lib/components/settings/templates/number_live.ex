defmodule Bonfire.UI.Common.Settings.NumberLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop keys, :any, required: true
  prop default_value, :number, default: 0

  @doc "The control's DOM id, which a `<label for>` names and a settings search result links to (`Bonfire.UI.Common.DeclaredSettingLive.dom_id/1`); on the shown value when read-only."
  prop id, :string, default: nil

  prop name, :string, required: true
  prop description, :string, default: nil

  prop unit, :string, default: nil

  prop scope, :any, default: nil

  prop read_only, :boolean, default: false

  prop class, :css_class, default: "input w-16"

  prop current_value, :any, default: :load_from_settings
  prop input, :string, default: nil

  def render(assigns) do
    assigns
    |> Bonfire.Common.Settings.LiveHandler.maybe_assign_input_value_from_keys()
    |> render_sface()
  end
end
