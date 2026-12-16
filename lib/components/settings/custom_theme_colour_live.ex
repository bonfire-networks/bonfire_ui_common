defmodule Bonfire.UI.Common.CustomThemeColourLive do
  @moduledoc "The picker of one custom theme colour. A colour being chosen shows in the editor's previews only; the page takes it when it is saved."
  use Bonfire.UI.Common.Web, :stateless_component

  prop color, :string, required: true
  @doc "What the colour is for, as the field's label"
  prop name, :string, required: true
  prop saved_color, :any, default: nil
  prop id_prefix, :string, required: true
  prop scope, :any, default: nil
  prop base_theme, :string, required: true
  @doc "The component that opens and closes the picker, ie. handles `edit_colour`"
  prop target, :any, default: nil

  defp close(js \\ %JS{}, assigns) do
    js
    |> JS.push("edit_colour", target: assigns.target, value: %{colour: nil})
    |> JS.focus(to: "##{assigns.id_prefix}-swatch-#{assigns.color}")
  end
end
