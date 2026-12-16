defmodule Bonfire.UI.Common.ThemeHelper do
  @moduledoc """
  Helper functions to handle theme selection and application.
  Uses the new OKLCH color format and updated CSS variable naming scheme.
  """
  use Bonfire.Common.Settings
  use Bonfire.Common.Localise

  # the nav sections, one list for both sidebars, each shown at a scope only when it holds a page there; ordered by task, slugs apart from the hand-written tabs'
  Settings.declare_settings_category(:you, name: l("You"), order: 1, icon: "ph:user-duotone")

  Settings.declare_settings_category(:look,
    name: l("Look"),
    order: 2,
    icon: "ph:paint-brush-duotone"
  )

  Settings.declare_settings_category(:content,
    name: l("Feeds & content"),
    order: 3,
    icon: "ph:rss-duotone"
  )

  Settings.declare_settings_category(:members_section,
    name: l("Members"),
    order: 4,
    icon: "ph:users-duotone"
  )

  Settings.declare_settings_category(:notifications_section,
    name: l("Notifications"),
    order: 5,
    icon: "ph:bell-duotone"
  )

  Settings.declare_settings_category(:privacy_safety,
    name: l("Privacy & safety"),
    order: 6,
    icon: "ph:shield-check-duotone"
  )

  Settings.declare_settings_category(:boundaries_section,
    name: l("Boundaries"),
    order: 7,
    icon: "ph:circles-three-duotone"
  )

  Settings.declare_settings_category(:features,
    name: l("Features"),
    order: 8,
    icon: "ph:squares-four-duotone"
  )

  Settings.declare_settings_category(:federation,
    name: l("Federation"),
    order: 9,
    icon: "ph:globe-duotone"
  )

  Settings.declare_settings_category(:integrations,
    name: l("Integrations"),
    order: 10,
    icon: "ph:plugs-duotone"
  )

  Settings.declare_settings_category(:your_data,
    name: l("Your data"),
    order: 11,
    icon: "ph:download-duotone"
  )

  Settings.declare_settings_category(:advanced,
    name: l("Advanced"),
    order: 12,
    icon: "ph:gear-six-duotone"
  )

  Settings.declare_settings_category(:appearance,
    name: l("Appearance"),
    description: l("Light or dark theme, accent colour and typeface"),
    parent: :look,
    order: 3
  )

  # Appearance's groups: child categories, so each shows as a headed section of the page
  Settings.declare_settings_category(:appearance_look,
    name: l("Look"),
    parent: :appearance,
    order: 1
  )

  Settings.declare_settings_category(:appearance_language,
    name: l("Language & time"),
    parent: :appearance,
    order: 2
  )

  Settings.declare_settings_category(:appearance_media,
    name: l("Media & avatars"),
    parent: :appearance,
    order: 3
  )

  Settings.declare_settings_category(:appearance_wording,
    name: l("Wording"),
    parent: :appearance,
    order: 4
  )

  import Bonfire.Common.Utils,
    only: [current_user: 1, current_account: 1, current_account_or_id: 1]

  @ui_presets ~w(stream typographic)
  @default_ui_preset "stream"
  # also the values of the `[:ui, :theme, :accent]` declaration in `accent/1`, which can't name this attribute (a declaration is evaluated outside the module): change both
  @accents ~w(blue ember moss plum ink)

  @doc """
  The scope's chosen interface preset, falling back through user, account and instance settings to Stream. Unknown values also resolve to Stream.

  Rendered as `data-ui-preset` on `<html>`. `assets/css/interface.css` supplies the default Stream presentation, including when the attribute is absent; explicit Typographic selects the client layout. LiveView updates the root attribute through `push_current_ui_preset/1`.
  """
  def ui_preset(assigns) do
    context = current_user(assigns) || current_account_or_id(assigns) || Map.get(assigns, :conn)

    # not `default_ui_preset/0`: `Settings.get` already merges the config scope under the user's,
    # so a flavour's value is found long before this default is reached
    Settings.declare_and_get(
      [
        category: :appearance_look,
        order: 1,
        name: l("Interface preset"),
        description: l("Choose the overall interface style"),
        scopes: [:user, :instance],
        type: {:enum, ~w(stream typographic)},
        labels: %{"stream" => l("Stream"), "typographic" => l("Typographic")}
      ],
      [:ui, :theme, :ui_preset],
      @default_ui_preset,
      context
    )
    |> normalize_ui_preset()
  end

  @doc """
  The preset a scope falls back to when it hasn't chosen one: whatever the flavour (or instance
  admin) set as `config :bonfire, :ui, theme: [ui_preset: ...]`, or `"stream"` if neither did.

  Ignores any user- or account-scoped choice (`scope: :instance`), so the settings form can
  preselect the instance default rather than assuming the built-in one.
  """
  def default_ui_preset do
    Settings.get([:ui, :theme, :ui_preset], @default_ui_preset, scope: :instance)
    |> normalize_ui_preset()
  end

  defp normalize_ui_preset(preset) when is_atom(preset) and not is_nil(preset),
    do: normalize_ui_preset(Atom.to_string(preset))

  defp normalize_ui_preset(preset) when preset in @ui_presets, do: preset
  defp normalize_ui_preset(_), do: @default_ui_preset

  @doc """
  Pushes a `set_ui_preset` event so root.html.heex's listener updates the
  `data-ui-preset` attribute on `<html>`. The listener ignores the event while a
  development `?ui_preset=` preview is active (`data-ui-preset-preview`), so query
  previews aren't clobbered on LiveView mount.
  """
  def push_current_ui_preset(socket) do
    push_ui_preset(socket, ui_preset(socket), remember: true)
  end

  @doc "Pushes a specific (normalised) preset — used when applying a just-saved value. `remember: true` only for the current user's own resolved value, see `push_current_theme/1`."
  def push_ui_preset(socket, preset_raw, opts \\ []) do
    Phoenix.LiveView.push_event(
      socket,
      "set_ui_preset",
      remembered(%{preset: normalize_ui_preset(preset_raw)}, opts)
    )
  end

  @doc "The accent colours a member can lay over any theme, in swatch order. Each is defined for light and dark in `assets/css/app.css` (`[data-accent]`)."
  def accents, do: @accents

  @doc "The accents as a picker's options, `{value, label}`, in swatch order (Customize and the site design Studio)."
  def accent_options, do: Enum.map(@accents, &{&1, accent_label(&1)})

  defp accent_label("blue"), do: l("Blue")
  defp accent_label("ember"), do: l("Ember")
  defp accent_label("moss"), do: l("Moss")
  defp accent_label("plum"), do: l("Plum")
  defp accent_label("ink"), do: l("Ink")

  @doc """
  The scope's accent colour (`[:ui, :theme, :accent]`), falling back through user, account and instance settings, or `nil` for the theme's own primary. Unknown values read as `nil`.

  Rendered as `data-accent` on `<html>`; a custom palette (`custom_theme_style/1`, inline on `<html>`) still wins over it.
  """
  def accent(assigns) do
    context = current_user(assigns) || current_account_or_id(assigns) || Map.get(assigns, :conn)

    Settings.declare_and_get(
      [
        category: :appearance_look,
        order: 3,
        name: l("Accent"),
        description: l("The colour laid over the theme, for links and buttons."),
        scopes: [:user, :instance],
        type: {:enum, ~w(blue ember moss plum ink)},
        # a map literal, not `accent_options/0`: only a literal keeps its `l/1` texts when the registry is built (`Bonfire.Common.ConfigSettingsRegistration`)
        # `nil` is its own option (as in `icon_weight/1`): an unset scope shows it rather than "Blue", and picking it clears the scope's own accent
        labels: %{
          nil => l("Theme colour"),
          "blue" => l("Blue"),
          "ember" => l("Ember"),
          "moss" => l("Moss"),
          "plum" => l("Plum"),
          "ink" => l("Ink")
        }
      ],
      [:ui, :theme, :accent],
      nil,
      context
    )
    |> normalize_accent()
  end

  defp normalize_accent(accent) when is_atom(accent) and not is_nil(accent),
    do: normalize_accent(Atom.to_string(accent))

  defp normalize_accent(accent) when accent in @accents, do: accent
  defp normalize_accent(_), do: nil

  @doc "Pushes the scope's accent so root.html.heex's `set_accent` listener updates `data-accent` on `<html>` (an empty accent removes it)."
  def push_current_accent(socket), do: push_accent(socket, accent(socket), remember: true)

  @doc "Pushes a specific accent, eg. one just saved."
  def push_accent(socket, accent_raw, opts \\ []) do
    Phoenix.LiveView.push_event(
      socket,
      "set_accent",
      remembered(%{accent: normalize_accent(accent_raw) || ""}, opts)
    )
  end

  @doc """
  Returns an allow-listed UI preset requested through the query string while running in development.

  This keeps interface explorations easy to reload and share locally without exposing an unsupported appearance setting in production.
  """
  def preview_ui_preset(conn, environment \\ Bonfire.Common.Config.env()) do
    requested_preset =
      conn
      |> Plug.Conn.fetch_query_params()
      |> Map.fetch!(:query_params)
      |> Map.get("ui_preset")

    if environment == :dev and requested_preset in @ui_presets do
      requested_preset
    end
  end

  @doc """
  Pushes a `set_theme` event so root.html.heex's listener updates `<html data-theme=…>`.
  No-op for non-binary themes; safe on disconnected sockets (push_event queues until connect).
  """
  def push_theme(socket, theme, opts \\ [])

  def push_theme(socket, theme, opts) when is_binary(theme),
    do: Phoenix.LiveView.push_event(socket, "set_theme", remembered(%{theme: theme}, opts))

  def push_theme(socket, _, _), do: socket

  @doc """
  Applies standard iframe-embed assigns: reads `"theme"` from params, pushes it,
  and sets the layout assigns shared by all embed LiveViews.
  """
  def setup_embed(socket, theme, force_static? \\ false) do
    socket
    |> push_theme(theme)
    |> Phoenix.Component.assign_new(:embed_theme, fn -> theme end)
    |> Phoenix.Component.assign_new(:force_static, fn -> force_static? end)
    |> Phoenix.Component.assign_new(:no_header, fn -> true end)
    |> Phoenix.Component.assign_new(:without_sidebar, fn -> true end)
    |> Phoenix.Component.assign_new(:without_secondary_widgets, fn -> true end)
    |> Phoenix.Component.assign_new(:sidebar_widgets, fn -> [] end)
  end

  @doc """
  Pushes the current theme for the given socket/assigns, resolving the user's
  preference. For the `:system` preference it pushes the `"system"` sentinel
  along with the configured light/dark theme names so the client can follow the
  device's `prefers-color-scheme` (and keep tracking it live). For fixed
  preferences it pushes the concrete theme name.
  """
  def push_current_theme(socket) do
    socket
    |> push_base_theme()
    # root.html.heex isn't reactive, so push the custom overrides to <html> (empty clears it)
    |> Phoenix.LiveView.push_event(
      "set_custom_theme",
      remembered(%{style: custom_theme_style(socket)}, remember: true)
    )
    |> push_current_icon_weight()
    |> push_current_ui_preset()
    |> push_current_accent()
  end

  @doc """
  Pushes the current scope's icon weight (see `icon_weight/1`).

  Needed because the root layout is rendered from the conn, which doesn't carry the
  current user on LiveView pages (the user is loaded at LiveView mount) — so like the
  theme, a user-scoped icon weight can only reach `<html>` via a pushed event.
  """
  def push_current_icon_weight(socket) do
    push_icon_weight(socket, icon_weight(socket), remember: true)
  end

  defp push_base_theme(socket) do
    case theme_config(socket) do
      %{mode: :system, light: light, dark: dark} ->
        Phoenix.LiveView.push_event(
          socket,
          "set_theme",
          remembered(%{theme: "system", light: light, dark: dark}, remember: true)
        )

      %{theme: theme} ->
        push_theme(socket, theme, remember: true)
    end
  end

  @doc """
  The custom theme's CSS variable declarations (`--color-base-100: #fff; …`) when a
  custom theme is active, otherwise an empty string.

  Set as an inline `style` on `<html>` in root.html.heex and pushed via `set_custom_theme`
  for live updates.

  The user's and the instance's overrides are stored under distinct keys (see
  `custom_theme_key/1`) and never mix:
  - a user/account that explicitly chose the `:custom` mode gets *their own* overrides only;
  - anyone following the instance default (no explicit choice of their own, including
    guests) gets the *instance* overrides when the instance's mode is `:custom`.
  """
  def custom_theme_style(assigns) do
    user = current_user(assigns)
    account = current_account_or_id(assigns)
    context = user || account || Map.get(assigns, :conn)

    case own_theme_preference(user) || own_theme_preference(account) do
      :custom ->
        # only set variables (not merged defaults), so unset ones follow the base theme
        Settings.get([:ui, :theme, :custom], %{}, context)
        |> normalize_custom_tokens()
        |> DaisyTheme.style_attr_overrides()

      nil ->
        if normalize_preference(Settings.get([:ui, :theme, :preferred], nil, context)) ==
             :custom do
          Settings.get([:ui, :theme, :custom_instance], %{}, context)
          |> normalize_custom_tokens()
          |> DaisyTheme.style_attr_overrides()
        else
          ""
        end

      _other_fixed_preference ->
        ""
    end
  end

  @icon_weights ~w(fill duotone light)

  @doc """
  The user's (or instance's) chosen icon weight — `"fill"`, `"duotone"` or `"light"`. When no scope chose one (or the stored value is unknown), the weight paired with the scope's interface preset, see `default_icon_weight_for/1`.

  Rendered as the `data-icon-weight` attribute on `<html>`: the matching
  `icons-<weight>.css` stylesheet (generated by `mix iconify.weight_variants`, see
  `Iconify.weight_variants_config/0`) overrides each icon's mask with that weight's
  glyph, so every icon shows one uniform weight regardless of how it was authored.
  """
  def icon_weight(assigns) do
    context = current_user(assigns) || Map.get(assigns, :conn)

    Settings.declare_and_get(
      [
        category: :appearance_look,
        order: 5,
        name: l("Icon style"),
        description: l("Choose the style of interface icons"),
        scopes: [:user, :instance],
        type: {:enum, ~w(fill duotone light)},
        # the fallback depends on the preset (`default_icon_weight_for/1`), so it can't be a literal default: `nil` is offered as its own option, so an unset scope shows that and picking it removes the scope's own choice
        labels: %{
          nil => l("Match the interface preset"),
          "fill" => l("Solid"),
          "duotone" => l("Duotone"),
          "light" => l("Light")
        }
      ],
      [:ui, :theme, :icon_weight],
      nil,
      context
    )
    |> normalize_icon_weight() ||
      default_icon_weight_for(ui_preset(assigns))
  end

  @doc """
  The icon weight an interface preset pairs with when a scope hasn't chosen one.

      iex> default_icon_weight_for("stream")
      "duotone"
      iex> default_icon_weight_for("typographic")
      "fill"
  """
  def default_icon_weight_for("typographic"), do: "fill"
  def default_icon_weight_for(_preset), do: "duotone"

  @doc """
  The icon weight a settings scope falls back to when it hasn't chosen one, for the settings form to preselect. The instance scope pairs with the instance default preset (ignoring the admin's own choice, like `default_ui_preset/0`); any other scope pairs with its effective preset.
  """
  def default_icon_weight(scope, _context) when scope in [:instance, "instance"],
    do: default_icon_weight_for(default_ui_preset())

  def default_icon_weight(_scope, context), do: default_icon_weight_for(ui_preset(context))

  defp normalize_icon_weight(weight) when is_atom(weight) and not is_nil(weight),
    do: normalize_icon_weight(Atom.to_string(weight))

  defp normalize_icon_weight(weight) when weight in @icon_weights, do: weight
  # unknown values count as unset so the preset pairing applies, rather than a fixed fallback
  defp normalize_icon_weight(_), do: nil

  @doc "The static path of the override stylesheet for a given icon weight."
  def icon_weight_css_href(weight),
    do: Bonfire.Common.Config.endpoint_module().static_path("/images/icons/icons-#{weight}.css")

  @doc "Each icon weight's override stylesheet, as a JSON object of weight to static path, for the root layout's script."
  def icon_weight_css_hrefs_json,
    do: @icon_weights |> Map.new(&{&1, icon_weight_css_href(&1)}) |> Jason.encode!()

  @doc """
  The `<link>` tag for the current scope's icon-weight override stylesheet.
  Included by `include_assets/2` next to the base `icons.css`.
  """
  def icon_weight_stylesheet(%{assigns: %{current_user_id: user_id}}) when not is_nil(user_id),
    # the root layout's script links it instead, for the weight it remembers for this user: a `<link>` here would be fetched before that script can correct it
    do: ""

  def icon_weight_stylesheet(conn) do
    weight = icon_weight(%{conn: conn})

    "<link data-icon-weight-css phx-track-static rel='stylesheet' href='#{icon_weight_css_href(weight)}'/>"
  end

  @doc """
  Pushes a `set_icon_weight` event so root.html.heex's listener updates the
  `data-icon-weight` attribute on `<html>` and swaps the override stylesheet.
  """
  def push_icon_weight(socket, weight_raw, opts \\ []) do
    weight = normalize_icon_weight(weight_raw)

    Phoenix.LiveView.push_event(
      socket,
      "set_icon_weight",
      remembered(%{weight: weight, href: icon_weight_css_href(weight)}, opts)
    )
  end

  # the root layout remembers a pushed look only when it is the current user's own resolved setting, not an embed's `?theme=` or a value just saved for another scope (eg. the instance)
  defp remembered(payload, opts),
    do: if(opts[:remember], do: Map.put(payload, :remember, true), else: payload)

  @doc """
  The theme mode explicitly chosen by the given scope alone (a user or account),
  ignoring values inherited from other scopes — `nil` means the scope has no choice
  of its own and follows the instance default.
  """
  def own_theme_preference(nil), do: nil

  def own_theme_preference(scoped) do
    # `preload: true` so `nil` reliably means "no own preference" rather than "settings
    # assoc wasn't loaded": a loaded assoc is used as-is (no query), an unloaded one is
    # fetched — otherwise a scope struct without preloaded settings would wrongly read as
    # following the instance and drop the user's chosen theme (mirrors the write path)
    Settings.__get__(
      [:ui, :theme, :preferred],
      nil,
      Bonfire.Common.Opts.to_options(scoped)
      |> Keyword.merge(one_scope_only: true, preload: true)
    )
    |> normalize_preference()
  end

  defp normalize_custom_tokens(tokens) when is_map(tokens) or is_list(tokens),
    do: Bonfire.Common.Enums.stringify_keys(tokens)

  defp normalize_custom_tokens(_), do: %{}

  @doc """
  The settings key under which custom-theme overrides are stored for the given scope.

  User and instance overrides use distinct keys so they stay independent — settings
  merge across scopes, so a shared key would blend a user's colours with the instance's.
  """
  def custom_theme_key(scope) when scope in [:instance, "instance"], do: :custom_instance
  def custom_theme_key(_scope), do: :custom

  @doc """
  Determines the current theme based on user preferences and context.

  Returns the concrete theme name string used as the server-rendered (and
  JS-disabled) fallback for the `data-theme` attribute. For the `:system`
  preference this is only a fallback — the actual theme is resolved client-side
  from `prefers-color-scheme` (see `theme_config/1` and `root.html.heex`).
  """
  def current_theme(assigns), do: theme_config(assigns).theme

  @doc """
  Resolves the full theme configuration for the given assigns/socket.

  Returns a map with:
  - `:mode` — `:system` (follow device `prefers-color-scheme`) or `:fixed`
  - `:theme` — concrete theme name for the SSR/no-JS `data-theme` fallback
  - `:light` / `:dark` — instance light/dark theme names the client switches between

  Handles special cases:
  - Light/dark preference → fixed
  - System preference → follows device settings client-side (dark as no-JS fallback)
  - Custom theme → fixed dark/base theme, custom colours applied via inline styles in `root.html.heex`
  """
  def theme_config(assigns) do
    # `Map.get/2` (not Access) so a `%Phoenix.LiveView.Socket{}` passed from the
    # push paths doesn't crash — it simply has no `:conn` key.
    context = current_user(assigns) || Map.get(assigns, :conn)

    preferred =
      Settings.declare_and_get(
        [
          category: :appearance_look,
          order: 2,
          name: l("Theme"),
          description: l("Light, dark, following the device, or custom colours."),
          scopes: [:user, :instance],
          type: {:enum, [:system, :light, :dark, :custom]},
          # the picker edits the custom colours too, which a select of the mode alone would leave out
          component: Bonfire.UI.Common.ChangeThemesLive,
          labels: %{
            system: l("Automatic"),
            light: l("Light"),
            dark: l("Dark"),
            custom: l("Custom colours")
          }
        ],
        [:ui, :theme, :preferred],
        :system,
        context
      )

    %{light: light, dark: dark} = theme_names(context)

    resolve_theme_config(preferred, light, dark)
  end

  @doc "The light and dark theme names a scope uses, each one that exists: what the page falls back to, and what the theme picker draws."
  def theme_names(context) do
    themes_light = Settings.get([:ui, :themes_light], ["light"], context) |> List.wrap()
    themes_dark = Settings.get([:ui, :themes_dark], ["dark"], context) |> List.wrap()
    # a name is kept if either mode lists it (eg. a flavour using its one light theme as dark too)
    known = Enum.map(themes_light ++ themes_dark, &to_string/1)

    light =
      Settings.get([:ui, :theme, :instance_theme_light], "light", context)
      |> known_theme_or_default(known, themes_light, "light")

    dark =
      Settings.get([:ui, :theme, :instance_theme], "dark", context)
      |> known_theme_or_default(known, themes_dark, "dark")

    %{light: light, dark: dark}
  end

  # A stale name (eg. a theme that is no longer compiled) matches no CSS, so the page would render unstyled: use the first theme listed for that mode instead.
  defp known_theme_or_default(theme, known, mode_themes, fallback) do
    name = normalize_theme_name(theme, fallback)

    if name in known do
      name
    else
      mode_themes |> List.first() |> normalize_theme_name(fallback)
    end
  end

  @doc """
  Maps a theme preference and the instance light/dark theme names to a resolved config map.

  Kept pure (no settings/context lookup) so the resolution logic is easy to test.

  ## Examples

      iex> Bonfire.UI.Common.ThemeHelper.resolve_theme_config(:light, "light", "dark")
      %{mode: :fixed, theme: "light", light: "light", dark: "dark"}

      iex> Bonfire.UI.Common.ThemeHelper.resolve_theme_config(:dark, "light", "dark")
      %{mode: :fixed, theme: "dark", light: "light", dark: "dark"}

      iex> Bonfire.UI.Common.ThemeHelper.resolve_theme_config(:custom, "light", "dark")
      %{mode: :fixed, theme: "dark", light: "light", dark: "dark"}

      iex> Bonfire.UI.Common.ThemeHelper.resolve_theme_config(:system, "light", "dark")
      %{mode: :system, theme: "dark", light: "light", dark: "dark"}
  """
  def resolve_theme_config(preferred, light, dark) do
    preferred = normalize_preference(preferred)
    light = normalize_theme_name(light, "light")
    dark = normalize_theme_name(dark, "dark")

    case preferred do
      :light -> %{mode: :fixed, theme: light, light: light, dark: dark}
      :dark -> %{mode: :fixed, theme: dark, light: light, dark: dark}
      :custom -> %{mode: :fixed, theme: dark, light: light, dark: dark}
      :system -> %{mode: :system, theme: dark, light: light, dark: dark}
      _ -> %{mode: :fixed, theme: dark, light: light, dark: dark}
    end
  end

  @doc "A stored theme mode as an atom (settings can hold it as a string)."
  def normalize_preference(preferred) when preferred in [:light, :dark, :custom, :system],
    do: preferred

  def normalize_preference("light"), do: :light
  def normalize_preference("dark"), do: :dark
  def normalize_preference("custom"), do: :custom
  def normalize_preference("system"), do: :system
  def normalize_preference(preferred), do: preferred

  defp normalize_theme_name(theme, fallback) when is_binary(theme) do
    if theme == "" do
      fallback
    else
      theme
    end
  end

  defp normalize_theme_name(theme, _fallback) when is_atom(theme) and not is_nil(theme),
    do: Atom.to_string(theme)

  defp normalize_theme_name(_theme, fallback), do: fallback
end
