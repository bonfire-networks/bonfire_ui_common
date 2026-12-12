defmodule Bonfire.UI.Common.Settings.NumberLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop keys, :any, required: true
  prop default_value, :number, default: 0

  @doc "The control's DOM id, which a `<label for>` names and a settings search result links to (`Bonfire.UI.Common.DeclaredSettingLive.dom_id/1`); on the shown value when read-only."
  prop id, :string, default: nil

  prop name, :string, required: true
  prop description, :string, default: nil

  prop unit, :string, default: nil

  @doc "The declaration's `min:` and `max:`, so the browser refuses an out-of-range number before saving (`Bonfire.Common.Settings.ValueType` refuses it too)."
  prop min, :number, default: nil
  prop max, :number, default: nil

  @doc "The browser's step for the field: `nil` for whole numbers, `\"any\"` to accept decimals. Only the browser's hint: the declared type and its `min:`/`max:` still decide what is saved, and a fixed step (eg. `\"0.1\"`) is not offered, since `\"any\"` is the only one a float row needs."
  prop step, :string, default: nil

  prop scope, :any, default: nil

  prop read_only, :boolean, default: false

  prop class, :css_class, default: "input w-24"

  prop current_value, :any, default: :load_from_settings
  prop input, :string, default: nil

  @doc "A parent scope's value, shown as the empty field's placeholder when this scope has none of its own (see `Bonfire.Common.Settings.LiveHandler.maybe_assign_input_value_from_keys/1`)."
  data inherited_value, :any, default: nil

  def render(assigns) do
    assigns
    |> Bonfire.Common.Settings.LiveHandler.maybe_assign_input_value_from_keys()
    # `maybe_assign_input_value_from_keys/1` only sets it when a parent scope has a value
    |> Map.put_new(:inherited_value, nil)
    |> render_sface()
  end
end
