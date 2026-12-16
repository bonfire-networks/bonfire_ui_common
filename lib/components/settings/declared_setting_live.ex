defmodule Bonfire.UI.Common.DeclaredSettingLive do
  @moduledoc """
  One settings row built from a declaration (`Bonfire.Common.Settings.declare_and_get/4`), for pages generated from `Bonfire.Common.ConfigSettingsRegistry.in_category/3`: the declared `type:` picks one of the existing settings widgets (`widget/1`), its `name:`, `description:` and `labels:` fill it, toggles and selects save on change, text on submit, and lists, links and images through their own components. A declaration that names a `component:` (an editor of its own, eg. the theme picker) renders it as the row, given the `scope`.

  The type→widget map of the Settings overhaul (Phase 2): a type with no widget yet shows its value in force without a control, as the registry page shows values, and gains a widget when a migrated setting needs one.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  alias Bonfire.UI.Common.MaskedSecretInputLive

  # a long value folds into a row showing it, opened in place to edit and save on its own
  @drill_rows [:input, :textarea, :list, :links, :secret]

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

  def render(assigns) do
    # a secret's value never reaches the page, whatever its type would render
    row =
      cond do
        Bonfire.Common.ConfigSettingsRegistry.secret?(assigns.keys) -> :secret
        # decided by the keys, not the declaration (see `widget/2`); the block shows itself read-only
        calm_module(assigns.keys) -> :calm_knobs
        true -> row(row_widget(assigns.declaration), assigns.read_only)
      end

    drill? = row in @drill_rows and not assigns.read_only

    assigns
    |> assign(:row, row)
    |> assign(:drill, drill?)
    |> assign(:pad, if(drill?, do: "px-4 pb-4 pt-1", else: "px-4 py-3"))
    # a secret's summary says whether it is set, below: its value is never read for it
    |> assign(:summary, if(drill? and row != :secret, do: summary(row, value_in_force(assigns))))
    |> assign(:shown_value, if(row == :value, do: value_in_force(assigns)))
    |> assign(:badge_label, get_in(assigns.declaration, [:badge, :label]))
    |> assign(
      :secret,
      if(row == :secret, do: secret_in_force(assigns.keys, assigns.scope, assigns[:__context__]))
    )
    |> secret_summary()
    |> render_sface()
  end

  defp secret_summary(%{row: :secret, secret: secret} = assigns) do
    assign(
      assigns,
      :summary,
      MaskedSecretInputLive.status_text(
        not is_nil(secret),
        Bonfire.Common.Secret.source(secret),
        assigns.scope || :user
      )
    )
  end

  defp secret_summary(assigns), do: assigns

  # the links editor and a declaration's own editor have no read-only state, so a viewer who may only look gets the value
  defp row(:links, true), do: :value
  defp row(:component, true), do: :value
  defp row(:ordered_subset, true), do: :value
  # a read-only row shows its value with no control, which the select does already
  defp row(:radios, true), do: :select
  defp row(row, _read_only), do: row

  # read as the controls read theirs, the parent scope's value when this scope has none
  defp value_in_force(assigns) do
    assigns
    |> assign(
      current_value: :load_from_settings,
      default_value: assigns.declaration[:default],
      input: nil
    )
    |> Bonfire.Common.Settings.LiveHandler.maybe_assign_input_value_from_keys()
    |> Bonfire.Common.Settings.LiveHandler.show_inherited_value()
    |> Map.get(:current_value)
  end

  @doc """
  What a folded drill-in row shows of its value: a text as it is (the row cuts it short), a list's items, a links list's count; `nil` when nothing is set.

      iex> summary(:input, "Internazionale")
      "Internazionale"
      iex> summary(:list, ["spoiler", "crypto*"])
      "spoiler, crypto*"
      iex> summary(:input, "")
      nil
  """
  def summary(_row, value) when value in [nil, "", []], do: nil

  def summary(:links, links) when is_list(links),
    do: lp("%{count} link", "%{count} links", length(links), count: length(links))

  def summary(:list, items) when is_list(items), do: Enum.map_join(items, ", ", &to_string/1)
  def summary(_row, value) when is_binary(value), do: value
  def summary(_row, value), do: Bonfire.UI.Common.ConfigSettingsListLive.format_value(value)

  @doc "A secret's value for the scope being edited, as a `Bonfire.Common.Secret` that says where it comes from (shown as set or not, never revealed), or `nil` when none is set: the instance's layers at instance scope, else the member's own over them."
  def secret_in_force(keys, scope, _context) when scope in [:instance, "instance"],
    do: Bonfire.Common.Settings.get(keys, nil, type: :secret, scope: :instance)

  def secret_in_force(keys, _scope, context),
    do: Bonfire.Common.Settings.get(keys, nil, type: :secret, current_user: current_user(context))

  @doc "Which widget a declared value type renders with, or `nil` for a type with none yet. A `:float` renders as the `:number` widget, which shows the stored value as text and has no slider or unit of its own. This is by type only: a row can also get the `:calm_knobs` widget from its keys, which `widget/2` decides."
  def widget(:boolean), do: :toggle
  def widget(:integer), do: :number
  def widget(:float), do: :number
  def widget({:enum, _}), do: :select
  def widget({:enum_from, _}), do: :select
  def widget({:enum_from_fun, _}), do: :select
  # text saves on submit with its own Save button, not on every keystroke (see the row's form)
  def widget(:string), do: :input
  def widget(:url), do: :input
  def widget(:text), do: :textarea
  def widget(:markdown), do: :textarea
  # a list edits through its own add and remove forms, so it renders outside the row's form
  def widget({:list, type}) when type in [:string, :domain], do: :list

  # shown and hidden lists with arrows, which move the saved list as a whole (`Bonfire.UI.Common.SettingsListsLive`)
  def widget({:ordered_subset, _}), do: :ordered_subset
  # an upload has its own form too, so it renders outside the row's form like a list
  def widget(:image), do: :image
  # the links editor saves through its own form too
  def widget({:list, :link}), do: :links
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
    if calm_module(keys), do: :calm_knobs, else: type_widget(declaration)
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

  # the widget its declaration gives, by type, with `widget:` and the labels' length choosing between a select and radios
  defp type_widget(declaration) do
    cond do
      enum?(declaration[:type]) -> enum_widget(declaration)
      # a choice whose two sides each need words, which a toggle's one description can't give both
      declaration[:type] == :boolean and declaration[:widget] == :radios -> :radios
      true -> widget(declaration[:type])
    end
  end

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
  The widget of a declared setting's row, or `nil` when it gets none: `widget/1` of its type, or `:value` (the value shown without a control) for a type with none, except an image whose declaration names no `upload:`, which stays where it is edited by hand (eg. the sign-in images, shown only for one layout), and a select with fewer than two options, which leaves nothing to choose (eg. the sign-in layout where the flavour lists only one).

      iex> row_widget(type: :image, upload: :banner)
      :image

      iex> row_widget(type: :image)
      nil

      iex> row_widget(type: :boolean)
      :toggle

      iex> row_widget(type: {:enum, ~w(minimal two_panels)})
      :select

      iex> row_widget(type: {:enum, ~w(minimal)})
      nil

      iex> row_widget(type: :map)
      :value

      iex> row_widget(name: "No type")
      :value

      iex> row_widget(type: {:enum, [:system, :dark]}, component: Bonfire.UI.Common.ChangeThemesLive)
      :component

      iex> row_widget(type: :url)
      :input

      iex> row_widget(type: {:enum_from_fun, {NotCalled, :options}})
      :select
  """
  def row_widget(declaration) do
    # an editor of its own (eg. the theme picker) is the row, whatever the type of the key it edits
    if declaration[:component], do: :component, else: type_row_widget(declaration)
  end

  defp type_row_widget(declaration) do
    case type_widget(declaration) do
      nil ->
        :value

      :image ->
        if upload(declaration), do: :image

      :select ->
        if options_per_viewer?(declaration) or length(options(declaration)) > 1, do: :select

      widget ->
        widget
    end
  end

  @doc """
  The options of an enum (or of a boolean declared `widget: :radios`: `false` then `true`), as `{value, label}` pairs for `SettingsSelectLive` and `SettingsRadiosLive`, in the enum's declared order: each value with its label from the declared `labels:` map, or itself as its label. A label for `nil` (picking no value) comes first. A `{:enum_from, keys}` lists the values configured at `keys` when rendered. A `{:enum_from_fun, {module, fun}}` lists what `module.fun(context)` gives for the viewer in `context`, labels included.
  """
  def options(declaration, context \\ nil)

  def options(declaration, context) when is_list(declaration) do
    case declaration[:type] do
      {:enum_from_fun, {module, fun}} -> module |> apply(fun, [context]) |> List.wrap()
      {:ordered_subset, {module, fun}} -> module |> apply(fun, [context]) |> List.wrap()
      _ -> listed_options(declaration)
    end
  end

  # options worked out per viewer are not counted for the one-option rule: there is no viewer to count them for, and asking would query on every row lookup
  defp options_per_viewer?(declaration), do: match?({:enum_from_fun, _}, declaration[:type])

  defp listed_options(declaration) do
    labels = declaration[:labels] || %{}

    values =
      if Map.has_key?(labels, nil),
        do: [nil | enum_values(declaration[:type])],
        else: enum_values(declaration[:type])

    Enum.map(values, &{&1, Map.get(labels, &1) || to_string(&1)})
  end

  defp enum_values({:enum, values}), do: values
  defp enum_values({:ordered_subset, values}) when is_list(values), do: values
  # a boolean shown as radios (`widget: :radios`): off first, as it is the usual default
  defp enum_values(:boolean), do: [false, true]

  # keys known only at runtime: `__get__/2` rather than the `get` macro, which registers its keys at compile time (as `ValueType.cast/3` does)
  defp enum_values({:enum_from, keys}), do: List.wrap(Config.__get__(keys, []))

  @doc """
  The two lists of an `{:ordered_subset, options}` row, as `[shown, hidden]` lists of items (the options' values as texts): what the key holds, in its order, then the other options in their declared order. What it holds is read for the scope being edited as the app reads it (a member's own, else the instance's), and `nil` (nothing stored) is every option shown. An item stored that is no longer an option is left out.

  Limits: a member's page shows the instance's list until they change it, and their first change saves the whole list as theirs. For `{module, fun}` options it calls `module.fun(socket)` (one call per load). `SettingsListsLive` calls it with the scope and the socket after `keys` and `declaration`.
  """
  def load_ordered_subset(keys, declaration, scope, socket) do
    all = declaration |> options(socket) |> Enum.map(fn option -> to_string(elem(option, 0)) end)

    stored =
      Bonfire.Common.Settings.__get__(keys, nil, ordered_subset_read_opts(scope, socket))

    shown =
      Bonfire.Common.Settings.OrderedSubset.arrange(stored, all, fixed_items(declaration, socket))

    [shown, all -- shown]
  end

  @doc "Saves the shown list of an `{:ordered_subset, options}` row (the first of `[shown, hidden]`) at `keys` for `scope`, in one write that replaces what was stored, without the fixed options, which are always shown where the options put them. The items stay texts (`put_raw`). The write is checked against the declaration as any write is, so one that is refused is not saved. Called by `SettingsListsLive` after `keys` and `declaration`."
  def save_ordered_subset(keys, declaration, [shown, _hidden], scope, socket) do
    Bonfire.Common.Settings.put_raw(keys, shown -- fixed_items(declaration, socket),
      scope: scope,
      current_user: current_user(socket)
    )
  end

  @doc "The text shown for each item of an `{:ordered_subset, options}` row, as a map of the item (the option's value as text) to its label (`options/2`)."
  def ordered_subset_labels(declaration, context),
    do:
      Map.new(options(declaration, context), fn option ->
        {to_string(elem(option, 0)), elem(option, 1)}
      end)

  @doc "The items of an `{:ordered_subset, options}` row that are fixed: always shown, in the place the options give them, and neither moved nor hidden. An option is fixed when it is given as `{value, label, :fixed}` (in a `{module, fun}` list of options)."
  def fixed_items(declaration, context),
    do: for({value, _label, :fixed} <- options(declaration, context), do: to_string(value))

  defp ordered_subset_read_opts(:user, socket), do: [current_user: current_user(socket)]
  defp ordered_subset_read_opts(scope, _socket), do: [scope: scope]

  @doc """
  How an image row uploads, from its declaration's `upload:`: `{:icon, uploader}` (square, resized by `uploader`) or `:banner` (cropped wide). `nil` when it says none, and the row then only shows the image. A hint in the declaration, as each image is processed differently on upload.

      iex> upload(upload: {:icon, Bonfire.Files.InstanceIconUploader})
      {:icon, Bonfire.Files.InstanceIconUploader}

      iex> upload(upload: :banner)
      :banner

      iex> upload(type: :image)
      nil
  """
  def upload(declaration) do
    case declaration[:upload] do
      {:icon, uploader} when is_atom(uploader) -> {:icon, uploader}
      :banner -> :banner
      _ -> nil
    end
  end

  @doc "The address of the image a row shows: the instance's stored one, or for a member's row their own or the one they inherit."
  def image_src(keys, :instance, context),
    do: Bonfire.Common.Settings.get(keys, nil, context[:instance_settings] || :instance)

  def image_src(keys, _scope, context), do: Bonfire.Common.Settings.get(keys, nil, context)

  # whom an upload is checked against and stored for (the upload handler passes `object || user` on): the instance, or the member uploading
  def upload_object(:instance), do: :instance
  def upload_object(_scope), do: nil

  @doc "A DOM id made from the key, stable across renders (`Bonfire.Common.Text.slug/2`, so module names' dots don't read as CSS classes in a selector)."
  def dom_id(keys),
    do: Bonfire.Common.Text.slug(["setting" | Enum.map(keys, &to_string/1)], truncate: false)
end
