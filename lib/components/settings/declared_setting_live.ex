defmodule Bonfire.UI.Common.DeclaredSettingLive do
  @moduledoc """
  One settings row built from a declaration (`Bonfire.Common.Settings.declare_and_get/4`), for pages generated from `Bonfire.Common.ConfigSettingsRegistry.in_category/3`: the declared `type:` picks one of the existing settings widgets (`widget/1`), its `name:`, `description:` and `labels:` fill it, and it saves through `Bonfire.Common.Settings:set` like any hand-written row.

  The type→widget map of the Settings overhaul (Phase 2): a type with no widget yet renders nothing, and gains one when a migrated setting needs it.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "The key, as the registry gives it (normalised by `Bonfire.Common.Config.keys_tree/1`)."
  prop keys, :list, required: true

  @doc "The declaration, translated (as `in_category/3` returns it)."
  prop declaration, :list, required: true

  prop scope, :any, default: nil

  @doc "Show the value without a control, for a viewer who may see the setting but not change it."
  prop read_only, :boolean, default: false

  @doc "The `dom_id/1` of the row to highlight (a search result's link), if it is this one."
  prop highlight, :string, default: nil

  @doc "Which widget a declared value type renders with, or `nil` for a type with none yet (the row then renders nothing, so such a setting can only be changed in code or config). A `:float` renders as the `:number` widget, which shows the stored value as text and has no slider or unit of its own."
  def widget(:boolean), do: :toggle
  def widget(:integer), do: :number
  def widget(:float), do: :number
  def widget({:enum, _}), do: :select
  def widget({:enum_from, _}), do: :select
  def widget(_), do: nil

  @doc """
  The options of an enum, as `{value, label}` pairs for `SettingsSelectLive`, in the enum's declared order: each value with its label from the declared `labels:` map, or itself as its label. A label for `nil` (picking no value) comes first. A `{:enum_from, keys}` lists the values configured at `keys` when rendered.
  """
  def options(declaration) do
    labels = declaration[:labels] || %{}

    values =
      if Map.has_key?(labels, nil),
        do: [nil | enum_values(declaration[:type])],
        else: enum_values(declaration[:type])

    Enum.map(values, &{&1, Map.get(labels, &1) || to_string(&1)})
  end

  defp enum_values({:enum, values}), do: values

  # keys known only at runtime: `__get__/2` rather than the `get` macro, which registers its keys at compile time (as `ValueType.cast/3` does)
  defp enum_values({:enum_from, keys}), do: List.wrap(Config.__get__(keys, []))

  @doc "A DOM id made from the key, stable across renders (`Bonfire.Common.Text.slug/2`, so module names' dots don't read as CSS classes in a selector)."
  def dom_id(keys),
    do: Bonfire.Common.Text.slug(["setting" | Enum.map(keys, &to_string/1)], truncate: false)
end
