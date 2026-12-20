defmodule Bonfire.UI.Common.EditWidgetsBarLive do
  @moduledoc """
  Edit mode's bottom bar. On a page opened by Customize (`with_done`), it holds the Layout · Look · Habits tabs and Done; Look and Habits open `CustomizeCardLive` above the bar. On a page that is always editing (a settings page), it shows only "Drag to rearrange" or Undo.

  Which tab is open is browser state: `data-customizing` and `data-widgets-editing` on `[data-widgets-editable]`, and `data-customize-tab` on the bar.
  """
  use Bonfire.UI.Common.Web, :stateless_component
  alias Phoenix.LiveView.JS

  @doc "The widget just removed, as `%{id, name}`, for Undo."
  prop removed, :any, default: nil

  @doc "Whether it has the tabs and Done: off for a page that is always editing (eg. a settings page)."
  prop with_done, :boolean, default: true

  @doc "The settings scope edited: `:instance` (the instance's defaults) has no \"Use instance defaults\"."
  prop scope, :any, default: nil

  @doc "Opens Customize on its Layout tab (the ✨ Customize button)."
  def customize_on(js \\ %JS{}) do
    js
    |> JS.set_attribute({"data-customizing", "true"}, to: "[data-widgets-editable]")
    |> show_tab("layout")
  end

  @doc "Switches to a Customize tab. Only Layout turns edit mode on, so the other tabs show the real page as their settings change it."
  def show_tab(js \\ %JS{}, tab) when tab in ~w(layout look habits) do
    js
    |> JS.set_attribute({"data-customize-tab", tab}, to: "#widgets_edit_bar")
    |> JS.set_attribute({"aria-checked", "false"},
      to: "#widgets_edit_bar [data-customize-tab-button]"
    )
    |> JS.set_attribute({"aria-checked", "true"},
      to: "#widgets_edit_bar [data-customize-tab-button=#{tab}]"
    )
    |> then(fn js -> if tab == "layout", do: edit_on(js), else: edit_off_only(js) end)
    |> then(fn js ->
      # Look's Typeface row renders on first open (see `CustomizeCardLive`)
      if tab == "look", do: JS.push(js, "load", target: "#customize_card"), else: js
    end)
  end

  @doc "Switches edit mode on, in the browser only (`data-widgets-editing`)."
  def edit_on(js \\ %JS{}),
    do: JS.set_attribute(js, {"data-widgets-editing", "true"}, to: "[data-widgets-editable]")

  @doc "Closes Customize and edit mode, and drops a pending Undo."
  def edit_off(js \\ %JS{}) do
    js
    |> edit_off_only()
    |> JS.remove_attribute("data-customizing", to: "[data-widgets-editable]")
    |> JS.push("Bonfire.UI.Common.Widgets:done")
  end

  defp edit_off_only(js),
    do: JS.remove_attribute(js, "data-widgets-editing", to: "[data-widgets-editable]")
end
