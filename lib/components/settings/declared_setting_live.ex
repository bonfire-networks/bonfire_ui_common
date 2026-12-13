defmodule Bonfire.UI.Common.DeclaredSettingLive do
  @moduledoc """
  One settings row built from a declaration (`Bonfire.Common.Settings.declare_and_get/4`), for pages generated from `Bonfire.Common.ConfigSettingsRegistry.in_category/3`: the declared `type:` picks one of the existing settings widgets (`widget/1`), its `name:`, `description:` and `labels:` fill it, and it saves through `Bonfire.Common.Settings:set` like any hand-written row.

  The type→widget map of the Settings overhaul (Phase 2): a type with no widget yet renders nothing, and gains one when a migrated setting needs it.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  # an enum whose labels fit a select stays one; a longer label is cut short there, so the row gets radios (`enum_widget/1`)
  @radios_from_label_length 30

  @doc "The key, as the registry gives it (normalised by `Bonfire.Common.Config.keys_tree/1`)."
  prop keys, :list, required: true

  @doc "The declaration, translated (as `in_category/3` returns it)."
  prop declaration, :list, required: true

  prop scope, :any, default: nil

  @doc "Show the value without a control, for a viewer who may see the setting but not change it."
  prop read_only, :boolean, default: false

  @doc "The `dom_id/1` of the row to highlight (a search result's link), if it is this one."
  prop highlight, :string, default: nil

  @doc "Which widget a declared value type renders with, or `nil` for a type with none yet (the row then renders nothing, so such a setting can only be changed in code or config). A `:float` renders as the `:number` widget, which shows the stored value as text and has no slider or unit of its own. This is by type only: a row can also get the `:calm_knobs` widget from its keys, which `widget/2` decides (an implicit rule, with limits, stated there)."
  def widget(:boolean), do: :toggle
  def widget(:integer), do: :number
  def widget(:float), do: :number
  def widget({:enum, _}), do: :select
  def widget({:enum_from, _}), do: :select
  def widget(_), do: nil

  @doc """
  The widget of a row, from its keys and its declared type: `:calm_knobs` for a row whose keys end in `:values` under a module that implements `Bonfire.Common.Settings.Calm`, else `widget/1` of the type.

  `:calm_knobs` is an implicit rule, as no declaration states it. It draws the Level 3 block (`Bonfire.UI.Common.Settings.Calm.AdvancedKnobsLive`), a row per entry of the module's `knobs/0`, and it assumes the module's other keys are named `:preset` and `:toggles` (as `Bonfire.Files.RemoteMediaPresets` names them). Limits:

  - a knob whose effective value is a number, or `:none`, gets a number input (blank is `:none`); any other knob gets a select
  - a select offers the values that the baseline and the presets of the module give that knob (and its current value), so a value that no preset or baseline gives, such as one that depends on a service that is not set up, is not offered until it is the stored value
  - a row is labelled from its knob name: for a module that exports `kinds/0`, a knob named `<prefix>_<kind>` reads "<prefix>, <kind>" (`direct_image` is "Direct messages, images"; only the prefixes `direct`, `non_public`, `public` and `max_size` have their own text, any other is made readable); any other knob is its name made readable. The knob name is the tooltip. A `max_size_*` knob shows the unit "MB" after its input
  - a knob named `direct_*` or `non_public_*` whose value is `:fasp_cache` shows the note that a media service only takes public media (it is kept here)
  - the block saves through `Bonfire.Common.Settings:set` and switches the module's `:preset` to `custom`, which that key must accept
  - to give a row of another shape the block, implement `Calm` in its module and end its keys in `:values`; for any other widget, declare a `type:`
  """
  def widget(keys, declaration) when is_list(declaration) do
    cond do
      calm_module(keys) -> :calm_knobs
      enum?(declaration[:type]) -> enum_widget(declaration)
      # a choice whose two sides each need words, which a toggle's one description can't give both
      declaration[:type] == :boolean and declaration[:widget] == :radios -> :radios
      true -> widget(declaration[:type])
    end
  end

  def widget(keys, type) do
    if calm_module(keys), do: :calm_knobs, else: widget(type)
  end

  @doc """
  The widget of an enum row, from its whole declaration: `:radios` or `:select` when it declares `widget:` as one of them; else `:radios` when any option's label is longer than #{@radios_from_label_length} characters (a long label is cut short in a select), else `:select`.

  Limits: the length is of the untranslated label, so a translation that is longer or shorter doesn't change the widget; a `{:enum_from, keys}` row is measured with the values configured when it renders. Radios are one per line (`Bonfire.UI.Common.SettingsRadiosLive`, `:list`), so an enum of many options is long; declare `widget: :select` for it.
  """
  def enum_widget(declaration) do
    case declaration[:widget] do
      widget when widget in [:radios, :select] ->
        widget

      _ ->
        if Enum.any?(options(declaration), fn {_value, label} ->
             String.length(to_string(label)) > @radios_from_label_length
           end),
           do: :radios,
           else: :select
    end
  end

  # a read-only row shows its value with no control, which the select does already
  defp shown_widget(:radios, true), do: :select
  defp shown_widget(widget, _read_only), do: widget

  defp enum?({:enum, _}), do: true
  defp enum?({:enum_from, _}), do: true
  defp enum?(_), do: false

  @doc "The module of a row whose keys end in `:values` under a module that implements `Bonfire.Common.Settings.Calm`, else `nil`."
  def calm_module(keys) do
    with [_ | _] <- keys,
         :values <- List.last(keys),
         mod when is_atom(mod) and not is_nil(mod) <- keys |> Enum.at(-2),
         true <- Code.ensure_loaded?(mod),
         true <-
           Bonfire.Common.Settings.Calm in (mod.module_info(:attributes)
                                            |> Keyword.get_values(:behaviour)
                                            |> List.flatten()) do
      mod
    else
      _ -> nil
    end
  end

  @doc "The rows of the knobs block for the keys of a `:calm_knobs` row (see `widget/2`), prefilled with the effective values. With `read_only`, each shows its value without a control."
  def knob_rows(keys, read_only \\ false) do
    mod = calm_module(keys)

    effective =
      Bonfire.Common.Settings.Calm.effective(mod,
        preset: :preset,
        values: List.last(keys),
        toggles: :toggles
      )

    offered = offered_values(mod)

    for knob <- mod.knobs() do
      value = Map.get(effective, knob)

      base = %{
        name: knob,
        label: knob_label(mod, knob),
        tooltip: to_string(knob),
        unit: knob_unit(knob)
      }

      cond do
        read_only ->
          Map.merge(base, %{kind: :read_only, value: value})

        value == :none or is_integer(value) ->
          Map.merge(base, %{kind: :number, value: if(value == :none, do: "", else: value)})

        true ->
          choices =
            [value | offered]
            |> Enum.reject(&is_nil/1)
            |> Enum.uniq()
            |> Enum.filter(&(&1 == value or mod.normalize_value(knob, &1) == &1))
            |> Enum.map(&{&1, Phoenix.Naming.humanize(&1)})

          Map.merge(base, %{kind: :choices, value: value, choices: choices})
          |> Map.merge(media_service_note(knob, value))
      end
    end
  end

  # a knob named `<prefix>_<kind>`, for a module that lists its `kinds/0` (and `scopes/0`): "Direct messages, images" for `direct_image`, and for any other prefix its readable name then the kind. Any other knob is its readable name.
  defp knob_label(mod, knob) do
    name = to_string(knob)
    kinds = if function_exported?(mod, :kinds, 0), do: mod.kinds(), else: []

    case Enum.find(kinds, &String.ends_with?(name, "_#{&1}")) do
      nil ->
        Phoenix.Naming.humanize(name)

      kind ->
        prefix = String.replace_suffix(name, "_#{kind}", "")
        "#{prefix_label(prefix)}, #{kind_label(kind)}"
    end
  end

  defp prefix_label("direct"), do: l("Direct messages")
  defp prefix_label("non_public"), do: l("Non-public posts")
  defp prefix_label("public"), do: l("Public posts")
  defp prefix_label("max_size"), do: l("Largest file")
  defp prefix_label(prefix), do: Phoenix.Naming.humanize(prefix)

  # shown after the knob's input, as `unit:` is on a declared number row
  defp knob_unit(knob) do
    if String.starts_with?(to_string(knob), "max_size_"), do: "MB"
  end

  defp kind_label(:image), do: l("images")
  defp kind_label(:video), do: l("videos")
  defp kind_label(:audio), do: l("audio")
  defp kind_label(:document), do: l("documents")
  defp kind_label(kind), do: to_string(kind)

  # a media service stores only public media, so on a row for another scope the choice of one keeps the media here
  defp media_service_note(knob, :fasp_cache) do
    if String.starts_with?(to_string(knob), ["direct_", "non_public_"]),
      do: %{note: l("Kept here: a media service only takes public media")},
      else: %{}
  end

  defp media_service_note(_knob, _value), do: %{}

  # the atoms that the baseline and the presets give the knobs
  defp offered_values(mod) do
    presets = Bonfire.Common.Settings.Calm.preset_names(mod) -- [:custom]

    for preset <- presets,
        values = Bonfire.Common.Settings.Calm.values_for_preset(mod, preset),
        {_knob, value} <- values,
        is_atom(value),
        value not in [nil, :none],
        uniq: true,
        do: value
  end

  @doc """
  The options of an enum (or of a boolean declared `widget: :radios`: `false` then `true`), as `{value, label}` pairs for `SettingsSelectLive` and `SettingsRadiosLive`, in the enum's declared order: each value with its label from the declared `labels:` map, or itself as its label. A label for `nil` (picking no value) comes first. A `{:enum_from, keys}` lists the values configured at `keys` when rendered.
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
  # a boolean shown as radios (`widget: :radios`): off first, as it is the usual default
  defp enum_values(:boolean), do: [false, true]

  # keys known only at runtime: `__get__/2` rather than the `get` macro, which registers its keys at compile time (as `ValueType.cast/3` does)
  defp enum_values({:enum_from, keys}), do: List.wrap(Config.__get__(keys, []))

  @doc "A DOM id made from the key, stable across renders (`Bonfire.Common.Text.slug/2`, so module names' dots don't read as CSS classes in a selector)."
  def dom_id(keys),
    do: Bonfire.Common.Text.slug(["setting" | Enum.map(keys, &to_string/1)], truncate: false)
end
