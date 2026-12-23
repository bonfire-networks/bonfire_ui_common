defmodule Bonfire.UI.Common.Settings.Calm.OverrideTogglesLive do
  @moduledoc """
  Level 2 of the calm-empowerment settings pattern (see `Bonfire.Common.Settings.Calm`): outcome-named override toggles that each bump a curated bundle of knobs ON TOP of the selected preset, without changing it.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "Settings scope"
  prop scope, :atom, default: :instance
  @doc "Used for the form's id and `data-scope` attribute."
  prop form_name, :string, required: true

  @doc "Optional data-role for the form (test selector hook)."
  prop form_role, :string, default: nil
  @doc "Form layout classes; override when a compact host surface needs a denser rhythm."
  prop form_class, :css_class, default: "p-4 border-b-hair border-divider flex flex-col gap-3"

  @doc "Optional classes added to every toggle row, for host-specific inset and interaction styling."
  prop row_class, :css_class, default: nil
  @doc "Override label typography for the host surface."
  prop name_class, :css_class, default: "text-sm font-normal text-base-content"
  @doc "Typography of a row's description."
  prop description_class, :css_class, default: "text-xs text-muted leading-snug"
  @doc "Classes of the switch itself."
  prop toggle_class, :css_class, default: "toggle toggle-primary toggle-xs"
  prop title, :string, default: nil
  @doc "Title typography classes; override to quiet the heading in secondary surfaces."
  prop title_class, :css_class, default: "text-sm font-medium text-base-content"
  prop description, :string, default: nil
  @doc "Toggle rows: maps with `:key`, `:name`, `:on` and optionally `:description`."
  prop rows, :list, required: true
  @doc "Form field prefix; each toggle submits as `<field_prefix>[<key>]`."
  prop field_prefix, :string, required: true
  @doc "data-role for each row / each toggle input (test selector hooks)."
  prop row_role, :string, default: "calm_override_group"
  prop toggle_role, :string, default: "calm_override_toggle"
end
