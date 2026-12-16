defmodule Bonfire.UI.Common.SettingsRadiosLive do
  @moduledoc """
  A setting chosen from a few options, saved through the surrounding form's `Bonfire.Common.Settings:set`.

  `variant`:
  - `:list` (the default): plain radios, one per line
  - `:segmented`: a row of segments, for two to four short options
  - `:theme_cards`: a small page preview per option, for theme modes (`"system"`, `"light"`, `"dark"`)
  - `:fonts`: a two-column grid of tiles, each a sample and the font's name set in that font (font labels as in `[:ui, :font_families]`)
  - `:swatches`: a round colour swatch per option, drawn with `data-accent` (values as in `ThemeHelper.accents/0`)

  Every variant but `:list` also shows `name` and `description` above the control, and mark a value this scope inherits ("Instance default") rather than chose.

  Options are `{value, label}`; a `:fonts` option may add a description, `{value, label, description}`.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  prop keys, :any, default: []
  prop options, :any, default: []
  prop default_value, :any, default: nil

  prop scope, :any, default: nil
  prop range, :boolean, default: false

  prop name, :string, default: nil
  prop description, :string, default: nil
  prop label, :string, default: nil

  @doc "How the options are drawn: `:list`, `:segmented`, `:theme_cards`, `:fonts` or `:swatches`."
  prop variant, :atom, default: :list

  @doc "For `:theme_cards`: the theme names drawn for light and dark, eg. `ThemeHelper.theme_config/1`'s `%{light: _, dark: _}`."
  prop theme_names, :map, default: %{light: "light", dark: "dark"}

  prop current_value, :any, default: :load_from_settings

  @doc "The option (as text) that carries a declared `badge:`: its radio gets `data-badge`, which a surrounding `group/badge` reads with CSS to show the badge while it is checked (`:list` variant only)"
  prop badge_on, :string, default: nil
  prop input, :string, default: nil

  data dom_id, :string, default: nil

  @doc "false when the value shown is inherited from a parent scope or the default, rather than this scope's own"
  data has_own_value, :any, default: nil

  def render(assigns) do
    assigns
    |> Bonfire.Common.Settings.LiveHandler.maybe_assign_input_value_from_keys()
    # `:list` doesn't mark a value as inherited, so it doesn't show one as chosen either
    |> then(fn assigns ->
      if assigns[:variant] != :list,
        do: Bonfire.Common.Settings.LiveHandler.show_inherited_value(assigns),
        else: assigns
    end)
    |> Map.put_new(:has_own_value, nil)
    |> then(&Map.put(&1, :dom_id, dom_id(&1[:input])))
    |> render_sface()
  end

  @doc "Whether `value` is the option shown as chosen."
  def checked?(current, value), do: current == value or to_string(current) == to_string(value)

  @doc "Splits an option into `{value, label, description}`."
  def option({value, label, description}), do: {value, label, description}
  def option({value, label}), do: {value, label, nil}
  def option(value), do: {value, to_string(value), nil}

  @doc "The theme name drawn in one half of a `:theme_cards` preview."
  def preview_theme(names, :light), do: to_string(names[:light] || "light")
  def preview_theme(names, :dark), do: to_string(names[:dark] || "dark")

  @doc "For the `:fonts` variant: the font's CSS family name and the stylesheet that defines it (see `Bonfire.UI.Common.FontHelper.resolve/1`)."
  def font_preview(value), do: Bonfire.UI.Common.FontHelper.resolve(to_string(value))

  defp dom_id(input), do: "set-" <> String.replace(to_string(input), ~r/[^A-Za-z0-9]+/, "-")
end
