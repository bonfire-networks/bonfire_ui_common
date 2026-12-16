defmodule Bonfire.UI.Common.CustomThemeGroupLive do
  @moduledoc "A line of the custom theme editor: a fill and the text on it as two swatches, a warning when they are hard to read together, and the picker of the one being edited."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "`%{name, description, colours, contrasts}`, where each contrast is `{warning, fill, text}`"
  prop group, :map, required: true
  @doc "The colour whose picker is open, if any"
  prop editing, :string, default: nil
  @doc "The component that opens a colour, ie. handles `edit_colour`"
  prop target, :any, default: nil
  prop custom_tokens, :map, default: %{}
  prop id_prefix, :string, required: true
  prop scope, :any, default: nil
  prop base_theme, :string, required: true
  prop theme_style, :string, default: ""

  @doc """
  What a swatch paints: a text colour is shown as letters on the fill it goes with.

      iex> swatch_style("primary")
      "background-color: var(--color-primary)"

      iex> swatch_style("primary-content")
      "background-color: var(--color-primary); color: var(--color-primary-content)"

      iex> swatch_style("base-content")
      "background-color: var(--color-base-100); color: var(--color-base-content)"
  """
  def swatch_style("base-content"), do: text_style("base-100", "base-content")

  def swatch_style(colour) do
    if text_colour?(colour),
      do: text_style(String.replace_suffix(colour, "-content", ""), colour),
      else: "background-color: var(--color-#{colour})"
  end

  defp text_style(fill, text),
    do: "background-color: var(--color-#{fill}); color: var(--color-#{text})"

  defp text_colour?(colour), do: String.ends_with?(colour, "-content")

  defp colour_name(group, colour),
    do: if(text_colour?(colour), do: l("%{name}: text", name: group.name), else: group.name)

  defp own_colour?(group, custom_tokens),
    do: Enum.any?(group.colours, &custom_tokens["color-#{&1}"])
end
