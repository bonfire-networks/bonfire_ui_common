defmodule Bonfire.UI.Common.SettingsToggleLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop id, :any, default: nil
  prop keys, :any, default: []
  prop scope, :any, default: nil
  prop compact, :boolean, default: false
  prop name, :string, default: nil
  prop description, :string, default: nil

  @doc "Show the description as an info icon's tooltip beside the name (and to screen readers), rather than as a line under it"
  prop description_tooltip, :boolean, default: false
  prop label, :string, default: nil
  prop default_value, :any, default: nil
  prop disabled_value, :any, default: false
  prop enabled_value, :any, default: true
  prop current_value, :any, default: :load_from_settings
  prop input, :string, default: nil
  prop show_label, :boolean, default: false

  @doc "For a declared `badge:`: `:checked` or `:unchecked`, the switch state the label shows in, read by CSS from the switch itself so it follows a flip with no trip to the server; `nil` shows the label as `show_label` says"
  prop label_follows, :atom, default: nil

  @doc "Show the switch in its state but disabled, sending nothing, for a viewer who may see the setting but not change it."
  prop read_only, :boolean, default: false

  @doc "Classes of the checkbox itself: a switch by default, or a check mark (`checkbox checkbox-sm`) where a grid of switches would read as a wall (notification preferences)"
  prop input_class, :css_class, default: "toggle toggle-sm toggle-primary"

  def render(assigns) do
    assigns
    |> Bonfire.Common.Settings.LiveHandler.maybe_assign_input_value_from_keys()
    |> Bonfire.Common.Settings.LiveHandler.show_inherited_value()
    |> render_sface()
  end
end
