defmodule Bonfire.UI.Common.ThemeThumbnailLive do
  @moduledoc "A small drawing of the app in a theme, for the theme picker: the colours come from the theme itself (`data-theme`), so it can't drift from what choosing it does. `:system` draws the light and dark themes, cut diagonally (side by side they read as one theme with a light sidebar)."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "The theme mode: `:system`, `:light`, `:dark` or `:custom`"
  prop mode, :atom, required: true
  prop light, :string, required: true
  prop dark, :string, required: true
  @doc "The custom colours, as CSS declarations, drawn for `:custom` only"
  prop custom_style, :string, default: ""
  @doc "Whether a colour being edited shows here before it is saved"
  prop live_preview, :boolean, default: false
  prop class, :css_class, default: nil

  @doc """
  The themes to draw on top of each other: `{theme, style, class}`.

      iex> layers(:light, "light", "dark", "")
      [{"light", "", nil}]

      iex> layers(:custom, "light", "dark", "--color-primary: #123456;")
      [{"dark", "--color-primary: #123456;", nil}]

      iex> [{"light", "", _cut}, {"dark", "", _other_cut}] = layers(:system, "light", "dark", "")
  """
  def layers(:light, light, _dark, _style), do: [{light, "", nil}]
  def layers(:custom, _light, dark, style), do: [{dark, style, nil}]

  def layers(:system, light, dark, _style),
    do: [
      # cut a little past the diagonal, so it doesn't show around the dark half's corners
      {light, "", "[clip-path:polygon(0_0,100%_0,100%_2%,2%_100%,0_100%)]"},
      {dark, "", "[clip-path:polygon(100%_0,100%_100%,0_100%)]"}
    ]

  def layers(_dark, _light, dark, _style), do: [{dark, "", nil}]
end
