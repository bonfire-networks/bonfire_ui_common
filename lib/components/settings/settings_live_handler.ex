defmodule Bonfire.Common.Settings.LiveHandler do
  use Bonfire.UI.Common.Web, :live_handler
  # import Bonfire.Boundaries.Integration

  # a visitor can pick a theme and a language for their own session
  @guest_allowed_events ~w(put_theme reset_theme put_custom_theme_token reset_custom_theme_token reset_custom_theme set_locale)

  @doc """
  Handles the settings events, told apart by the first argument.

  ## "delete"

  Removes a setting, so whatever it defaults to applies again: the counterpart of `put`, with `keys` the same `"a:b:c"` string.

  What a "Default" choice sends (`SettingsToggleThroupleLive`'s middle segment), since storing a blank would be a value of its own rather than no choice. Keys are read as existing atoms, since that is what a setting is stored under.

  ## "calm_reset"

  Put a calm-settings consumer (see `Bonfire.Common.Settings.Calm`) back to its defaults: drop the admin's saved preset/toggles/knobs and undo whatever those had projected onto the running system.

  The module arrives as a form param, so it is resolved to an EXISTING module and then required to implement the Calm behaviour and expose `reset_to_defaults/0`, as a param can never name something arbitrary to call. The reset skips the boundary check, so it checks here, rather than relying on the page's gate, that the user may configure the instance (`Bonfire.Common.Settings.can_configure_instance?/1`: the admin flag or `:configure`, as for the saves on the same page).

  ## "reset_theme"

  Reverts the scope's own theme choices (mode + light/dark theme names) so the instance defaults cascade through again ("Follow instance theme", the default for new users).

  Keeps the scope's saved custom-theme overrides: they only apply when the `:custom` mode is explicitly chosen again, and this way it isn't lost by trying out the instance theme.

  ## "put_custom_theme_token"

  Saves one allow-listed custom-theme token, and applies the updated theme immediately.

  ## "reset_custom_theme_token"

  Removes one stored custom-theme token so it inherits from the configured base theme again.

  ## "reset_custom_theme"

  Resets the whole custom theme by removing every stored override.

  Configured instance defaults may return when configuration is reloaded.
  """
  def handle_event("put", %{"keys" => keys, "values" => value} = params, socket) do
    with {:ok, settings} <-
           keys
           |> String.split(":")
           #  |> debug()
           |> Bonfire.Common.Settings.put(value, scope: params["scope"], socket: socket) do
      # debug(settings, "done")
      {:noreply,
       socket
       |> maybe_assign_context(settings)
       |> assign_flash(:info, l("Settings saved"))}
    end
  end

  def handle_event("delete", %{"keys" => keys} = params, socket) do
    with {:ok, settings} <-
           keys
           |> String.split(":")
           |> Enum.map(&Types.maybe_to_atom!/1)
           |> Bonfire.Common.Settings.delete(scope: params["scope"], socket: socket) do
      {:noreply,
       socket
       |> maybe_assign_context(settings)
       |> maybe_push_nav_layout_reset(keys, params)
       |> maybe_push_font_reset(keys, params)
       |> maybe_flash_saved(params)}
    end
  end

  def handle_event("calm_reset", %{"module" => module}, socket) do
    with true <- Bonfire.Common.Settings.can_configure_instance?(socket),
         mod when not is_nil(mod) <- calm_consumer(module) do
      mod.reset_to_defaults()

      {:noreply, assign_flash(socket, :info, l("Reset to the defaults for this instance"))}
    else
      _ -> {:noreply, assign_flash(socket, :error, l("Sorry, you cannot change these settings"))}
    end
  end

  def handle_event("set", attrs, socket) when is_map(attrs) do
    with {:ok, settings} <-
           Map.drop(attrs, ["_target", "_quiet"])
           |> drop_unused_form_keys()
           # a control that saves on click (`SettingsToggleThroupleLive`) sends its input name as one flat key, which `Settings.set/2` would drop as unknown
           |> Enums.as_form_params()
           |> Map.put("scope", scope_selector(attrs) || e(assigns(socket), :scope, nil))
           |> Bonfire.Common.Settings.set(socket: socket) do
      # debug(settings, "settings saved")
      maybe_put_locale(attrs)
      look_attrs = unprefixed_look_attrs(attrs)

      {:noreply,
       socket
       |> maybe_assign_context(settings)
       |> maybe_push_own_look(look_attrs)
       |> maybe_push_theme(look_attrs)
       |> maybe_flash_saved(attrs)}
    end
  end

  def handle_event("save", attrs, socket) when is_map(attrs) do
    with {:ok, settings} <-
           Map.drop(attrs, ["_target", "scope"])
           |> drop_unused_form_keys()
           |> maybe_put_scope(scope_selector(attrs))
           |> Bonfire.Common.Settings.set(socket: socket) do
      {
        :noreply,
        socket
        |> maybe_assign_context(settings)
        |> assign_flash(:info, l("Settings saved"))
        #  |> redirect_to("/")
      }
    end
  end

  def handle_event("put_theme", %{"keys" => keys, "values" => value} = params, socket) do
    with {:ok, settings} <-
           keys
           |> String.split(":")
           |> Bonfire.Common.Settings.put(value, scope: params["scope"], socket: socket) do
      # refresh context + push the theme so it applies live without a reload
      {:noreply,
       socket
       |> maybe_assign_context(settings)
       |> Bonfire.UI.Common.ThemeHelper.push_current_theme()
       |> assign_flash(:info, l("Theme changed and loaded :-)"))}
    end
  end

  def handle_event("reset_theme", params, socket) do
    scope = params["scope"]

    # one key at a time, threading the refreshed context into the next call: writes
    # start from the scope's preloaded settings, so reusing the original socket would
    # make the last delete resurrect the keys removed before it
    with {:ok, socket} <- delete_theme_key(socket, :preferred, scope),
         {:ok, socket} <- delete_theme_key(socket, :instance_theme, scope),
         {:ok, socket} <- delete_theme_key(socket, :instance_theme_light, scope) do
      {:noreply,
       socket
       |> Bonfire.UI.Common.ThemeHelper.push_current_theme()
       |> maybe_flash_saved(params, l("You are now following the instance theme"))}
    else
      # a failed delete must still return a valid reply (never a bare error tuple, which
      # would crash the LiveView); re-push the theme so whatever was applied stays in sync
      other ->
        error(other, "Could not fully reset the theme to follow the instance")

        {:noreply,
         socket
         |> Bonfire.UI.Common.ThemeHelper.push_current_theme()
         |> assign_flash(:error, l("Could not update your theme, please try again"))}
    end
  end

  def handle_event(
        "put_custom_theme_token",
        %{"token" => token, "value" => value} = params,
        socket
      )
      when is_binary(token) do
    theme_key = Bonfire.UI.Common.ThemeHelper.custom_theme_key(params["scope"])

    with {:ok, value} <- DaisyTheme.normalize_value(token, value),
         {:ok, settings} <-
           Bonfire.Common.Settings.put_raw([:ui, :theme, theme_key, token], value,
             scope: params["scope"],
             socket: socket
           ) do
      {:noreply,
       socket
       |> maybe_assign_context(settings)
       |> Bonfire.UI.Common.ThemeHelper.push_current_theme()
       |> assign_flash(:info, l("Settings saved"))}
    else
      :error ->
        {:noreply, assign_flash(socket, :error, l("Invalid theme value"))}

      other ->
        error(other, "Could not save custom theme token")

        {:noreply,
         assign_flash(socket, :error, l("Could not update the theme, please try again"))}
    end
  end

  def handle_event("reset_custom_theme_token", %{"token" => token} = params, socket)
      when is_binary(token) do
    theme_key = Bonfire.UI.Common.ThemeHelper.custom_theme_key(params["scope"])

    with true <- Enum.any?(DaisyTheme.keys(), &(&1.name == token)),
         {:ok, socket} <-
           delete_custom_theme_token_variants(socket, theme_key, token, params["scope"]) do
      {:noreply,
       socket
       |> Bonfire.UI.Common.ThemeHelper.push_current_theme()
       |> assign_flash(:info, l("Theme override removed"))}
    else
      false ->
        {:noreply, assign_flash(socket, :error, l("Unknown theme setting"))}

      other ->
        error(other, "Could not reset custom theme token")

        {:noreply,
         assign_flash(socket, :error, l("Could not reset the theme setting, please try again"))}
    end
  end

  def handle_event("reset_custom_theme", params, socket) do
    theme_key = Bonfire.UI.Common.ThemeHelper.custom_theme_key(params["scope"])

    with {:ok, settings} <-
           Bonfire.Common.Settings.delete([:ui, :theme, theme_key],
             scope: params["scope"],
             socket: socket
           ) do
      {:noreply,
       socket
       |> maybe_assign_context(settings)
       |> Bonfire.UI.Common.ThemeHelper.push_current_theme()
       |> assign_flash(:info, l("Custom theme overrides removed"))}
    else
      other ->
        error(other, "Could not reset custom theme")

        {:noreply,
         assign_flash(socket, :error, l("Could not reset the custom theme, please try again"))}
    end
  end

  def handle_event(
        "extension:toggle",
        %{"extension" => extension, "value" => "on"} = attrs,
        socket
      ) do
    extension_toggle(extension, nil, attrs, socket)
  end

  def handle_event("extension:toggle", %{"extension" => extension} = attrs, socket) do
    extension_toggle(extension, true, attrs, socket)
  end

  def handle_event("toggle_extensions_configuration", params, socket) do
    scope = e(params, "scope", nil) || e(assigns(socket), :scope, nil)
    current_user = current_user(socket)

    current_value =
      Bonfire.Common.Settings.get(
        [:ui, :enable_extensions_configuration],
        false,
        current_user: current_user,
        scope: scope,
        name: l("Power user mode"),
        description: l("Enable turning extensions on and off.")
      )

    with {:ok, settings} <-
           Bonfire.Common.Settings.put(
             [:ui, :enable_extensions_configuration],
             !current_value,
             scope: scope,
             current_user: current_user
           ) do
      {:noreply,
       socket
       |> maybe_assign_context(settings)
       |> assign_flash(:info, l("Settings saved"))}
    end
  end

  # LiveHandler
  def handle_event(
        "set_locale",
        %{"Elixir.Bonfire.Common.Localise.Cldr" => %{"default_locale" => _locale}} = params,
        socket
      ) do
    handle_event("set", params, socket)
  end

  def handle_event("set_locale", %{"locale" => locale} = params, socket) do
    handle_event(
      "set_locale",
      Map.merge(params, %{"Elixir.Bonfire.Common.Localise.Cldr" => %{"default_locale" => locale}}),
      socket
    )
  end

  def handle_event(
        "reorder_widget",
        %{
          "old_index" => _old_index,
          "new_index" => _new_index,
          "parent_item" => parent_item,
          "source_item" => _source_item,
          "target_order" => target_order
        },
        socket
      ) do
    with {:ok, settings} <-
           save_widget_order(parent_item, target_order, current_user: current_user(socket)) do
      {
        :noreply,
        socket |> maybe_assign_context(settings)
      }
    end
  end

  def handle_event(
        "reorder_sub_widget",
        %{
          "old_index" => _old_index,
          "new_index" => _new_index,
          "parent_item" => parent_item,
          "source_item" => _source_item,
          "target_order" => target_order
        },
        socket
      ) do
    with {:ok, settings} <-
           save_widget_order(
             parent_item,
             target_order,
             [current_user: current_user(socket)],
             :sub_widget_order
           ) do
      {
        :noreply,
        socket |> maybe_assign_context(settings)
      }
    end
  end

  @doc "Stores an uploaded image's address at `settings_key` for `scope`: the `set_fn` of the upload components (`Bonfire.Files.Web.UploadIconLive` and its siblings), which pass `:icon` or `:banner` for the version whose address to keep."
  def set_image_setting(kind, scope, uploaded_media, settings_key, socket)
      when kind in [:icon, :banner] do
    url = image_url(kind, uploaded_media)

    with {:ok, settings} <-
           Bonfire.Common.Settings.put(
             settings_key,
             url,
             scope: scope,
             socket: socket
           ) do
      {
        :noreply,
        socket
        |> assign_flash(
          :info,
          if(kind == :icon, do: l("Icon changed!"), else: l("Image changed!"))
        )
        |> assign(src: url)
        |> maybe_assign_context(settings)
      }
    else
      # refused by the key's declared type (eg. `:image`, `Bonfire.UI.Common.GuestBoardLive.banner_image/0`)
      {:error, message} when is_binary(message) ->
        {:noreply, assign_flash(socket, :error, message)}

      other ->
        other
    end
  end

  defp image_url(:icon, uploaded_media), do: Bonfire.Files.permanent_url(nil, uploaded_media)

  defp image_url(:banner, uploaded_media),
    do: Bonfire.Files.BannerUploader.permanent_url(uploaded_media)

  # a param names a module only if that module already exists, implements Calm, and opts into being resettable, anything else resolves to nil
  defp calm_consumer(name) do
    with mod when is_atom(mod) and not is_nil(mod) <- Types.maybe_to_module(name),
         true <- Code.ensure_loaded?(mod),
         behaviours =
           mod.module_info(:attributes) |> Keyword.get_values(:behaviour) |> List.flatten(),
         true <- Bonfire.Common.Settings.Calm in behaviours,
         true <- function_exported?(mod, :reset_to_defaults, 0) do
      mod
    else
      _ -> nil
    end
  end

  # a row generated from a declaration names its input from the registry's keys, which start with the top-level otp_app (`bonfire[ui][font_family]`), while a hand-written row uses the bare keys (`ui[font_family]`): the look pushes below match the bare shape, so a generated row's change is reshaped to it
  defp unprefixed_look_attrs(%{"_target" => [app, "ui" | rest]} = attrs) do
    case attrs do
      %{^app => %{"ui" => ui}} ->
        if app == to_string(Bonfire.Common.Config.top_level_otp_app()),
          do: Map.merge(attrs, %{"_target" => ["ui" | rest], "ui" => ui}),
          else: attrs

      _ ->
        attrs
    end
  end

  defp unprefixed_look_attrs(attrs), do: attrs

  # instance settings set the instance's look (what visitors get, members' defaults), not the admin's own screen, so their font, icons, style and accent aren't pushed to the admin's page (site design Studio, instance Preferences); the theme push resolves the admin's own anyway
  defp maybe_push_own_look(socket, attrs) do
    case to_string(scope_selector(attrs) || e(assigns(socket), :scope, nil)) do
      "instance" ->
        socket

      # the profile's own value, if any, still wins over the account's, so the page wouldn't change
      "account" ->
        if profile_has_own_look?(socket, attrs),
          do: socket,
          else: push_submitted_look(socket, attrs)

      _ ->
        push_submitted_look(socket, attrs)
    end
  end

  defp push_submitted_look(socket, attrs) do
    socket
    |> maybe_push_font(attrs)
    |> maybe_push_icon_weight(attrs)
    |> maybe_push_ui_preset(attrs)
    |> maybe_push_nav_layout(attrs)
    |> maybe_push_accent(attrs)
  end

  defp profile_has_own_look?(socket, %{"_target" => [_ | _] = target}) do
    case current_user(socket) do
      nil ->
        false

      user ->
        !is_nil(
          Bonfire.Common.Settings.get(
            Enum.map(target, &Bonfire.Common.Types.maybe_to_atom/1),
            nil,
            current_user: user,
            one_scope_only: true
          )
        )
    end
  end

  defp profile_has_own_look?(_socket, _attrs), do: false

  defp maybe_push_ui_preset(socket, %{
         "_target" => ["ui", "theme", "ui_preset"],
         "ui" => %{"theme" => %{"ui_preset" => preset}}
       }) do
    socket
    |> Bonfire.UI.Common.ThemeHelper.push_ui_preset(preset)
    # a scope with no icon weight of its own follows the preset's pairing, so the icons change with it
    |> Bonfire.UI.Common.ThemeHelper.push_current_icon_weight()
  end

  defp maybe_push_ui_preset(socket, _attrs), do: socket

  # the nav lives in PersistentLive, a separate LiveView, so it is told rather than pushed to the browser
  defp maybe_push_nav_layout(socket, %{
         "_target" => ["ui", "nav_layout"],
         "ui" => %{"nav_layout" => layout}
       }) do
    Bonfire.UI.Common.PersistentLive.maybe_send(socket, %{
      nav_layout: Bonfire.UI.Common.NavTilesLive.normalize_layout(layout)
    })

    socket
  end

  defp maybe_push_nav_layout(socket, _attrs), do: socket

  # Customize's reset deletes the key: the nav follows what the scope falls back to, read from the refreshed context. An instance reset leaves the admin's own nav alone, as `maybe_push_own_look/2` does for a save.
  defp maybe_push_nav_layout_reset(socket, "ui:nav_layout", params) do
    if to_string(params["scope"] || e(assigns(socket), :scope, nil)) != "instance" do
      Bonfire.UI.Common.PersistentLive.maybe_send(socket, %{
        nav_layout: Bonfire.UI.Common.NavTilesLive.nav_layout(assigns(socket))
      })
    end

    socket
  end

  defp maybe_push_nav_layout_reset(socket, _keys, _params), do: socket

  # as for the nav layout: `reset_theme`, which ends Customize's reset, pushes the theme but not the font
  defp maybe_push_font_reset(socket, "ui:font_family", params) do
    if to_string(params["scope"] || e(assigns(socket), :scope, nil)) == "instance",
      do: socket,
      else: Bonfire.UI.Common.FontHelper.push_current_font(socket)
  end

  defp maybe_push_font_reset(socket, _keys, _params), do: socket

  # a form that saves as you click (Customize) sends `_quiet` so each click doesn't flash; so does Customize's reset, which deletes several keys in a row
  defp maybe_flash_saved(socket, attrs, message \\ nil)
  defp maybe_flash_saved(socket, %{"_quiet" => "true"}, _message), do: socket

  defp maybe_flash_saved(socket, _attrs, message),
    do: assign_flash(socket, :info, message || l("Settings saved"))

  # the theme mode chosen from a form (eg. Customize's Look tab) applies live, as `put_theme` does
  defp maybe_push_theme(socket, %{"_target" => ["ui", "theme", "preferred"]}),
    do: Bonfire.UI.Common.ThemeHelper.push_current_theme(socket)

  defp maybe_push_theme(socket, _attrs), do: socket

  defp maybe_push_accent(socket, %{
         "_target" => ["ui", "theme", "accent"],
         "ui" => %{"theme" => %{"accent" => accent}}
       }),
       do: Bonfire.UI.Common.ThemeHelper.push_accent(socket, accent)

  defp maybe_push_accent(socket, _attrs), do: socket

  # picking "Match the interface preset" sends no weight: the scope then follows its preset's pairing, as after a preset change
  defp maybe_push_icon_weight(socket, %{
         "_target" => ["ui", "theme", "icon_weight"],
         "ui" => %{"theme" => %{"icon_weight" => weight}}
       })
       when weight in [nil, ""],
       do: Bonfire.UI.Common.ThemeHelper.push_current_icon_weight(socket)

  defp maybe_push_icon_weight(socket, %{
         "_target" => ["ui", "theme", "icon_weight"],
         "ui" => %{"theme" => %{"icon_weight" => weight}}
       }),
       do: Bonfire.UI.Common.ThemeHelper.push_icon_weight(socket, weight)

  defp maybe_push_icon_weight(socket, _attrs), do: socket

  defp maybe_push_font(socket, %{
         "_target" => ["ui", "font_family"],
         "ui" => %{"font_family" => font}
       })
       when is_binary(font) and font != "",
       do: Bonfire.UI.Common.FontHelper.push_font(socket, font)

  defp maybe_push_font(socket, _attrs), do: socket

  # LiveView's client appends `_unused_<field>` markers for form inputs the user
  # didn't touch (see `Phoenix.Component.used_input?/1`). These are form-tracking
  # artifacts, not settings: if persisted they pollute stored config (e.g. a stray
  # `"_unused_reject_unsigned"` string key breaks `Keyword.keyword?` reads of the
  # whole branch). Strip them recursively before handing params to `Settings.set`.
  defp drop_unused_form_keys(attrs) when is_map(attrs) and not is_struct(attrs) do
    attrs
    |> Enum.reject(fn {k, _v} -> is_binary(k) and String.starts_with?(k, "_unused_") end)
    |> Map.new(fn {k, v} -> {k, drop_unused_form_keys(v)} end)
  end

  defp drop_unused_form_keys(other), do: other

  # the scope from the browser is only a selector (`user`, `account`, `instance` or an object id): anything else is ignored, and `Settings.check_scope/2` checks the permission
  defp maybe_put_scope(attrs, nil), do: attrs
  defp maybe_put_scope(attrs, scope), do: Map.put(attrs, "scope", scope)

  defp scope_selector(attrs) do
    case e(attrs, "scope", nil) do
      scope when is_binary(scope) and scope != "" -> scope
      _ -> nil
    end
  end

  @doc """
  Saves a widget list's order as `%{key => position}` under `[:ui, setting, parent_item]`, as read by `Bonfire.UI.Common.WidgetsLive.sort_by_saved_order/3`.
  """
  def save_widget_order(parent_item, target_order, opts, setting \\ :widget_order) do
    Bonfire.Common.Settings.put(
      [:ui, setting, parent_item],
      target_order
      |> Enum.reject(&is_nil/1)
      |> Enum.with_index()
      |> Map.new(fn {item, index} -> {maybe_to_atom(item), index} end),
      opts
    )
  end

  defp delete_theme_key(socket, key, scope) do
    with {:ok, settings} <-
           Bonfire.Common.Settings.delete([:ui, :theme, key],
             scope: scope,
             socket: socket
           ) do
      {:ok, maybe_assign_context(socket, settings)}
    end
  end

  # Settings loaded from JSON can contain either form even though new writes use strings.
  # Remove both so old and mixed settings reset reliably without atomising arbitrary input.
  defp delete_custom_theme_token_variants(socket, theme_key, token, scope) do
    stored_theme =
      Bonfire.Common.Settings.__get__(
        [:ui, :theme, theme_key],
        %{},
        scope
        |> scoped(socket.assigns.__context__)
        |> Bonfire.Common.Opts.to_options()
        |> Keyword.merge(scope: scope, one_scope_only: true, preload: true)
      )

    stored_keys =
      [token, existing_atom(token)]
      |> Enum.reject(&is_nil/1)
      |> Enum.filter(&stored_theme_has_key?(stored_theme, &1))

    Enum.reduce_while(stored_keys, {:ok, socket}, fn stored_key, {:ok, current_socket} ->
      case Bonfire.Common.Settings.delete([:ui, :theme, theme_key, stored_key],
             scope: scope,
             socket: current_socket
           ) do
        {:ok, settings} ->
          {:cont, {:ok, maybe_assign_context(current_socket, settings)}}

        error ->
          {:halt, error}
      end
    end)
  end

  defp stored_theme_has_key?(theme, key) when is_map(theme), do: Map.has_key?(theme, key)

  defp stored_theme_has_key?(theme, key) when is_list(theme) and is_atom(key),
    do: Keyword.has_key?(theme, key)

  defp stored_theme_has_key?(_theme, _key), do: false

  defp existing_atom(value) do
    String.to_existing_atom(value)
  rescue
    ArgumentError -> nil
  end

  defp extension_toggle(extension, disabled?, attrs, socket) do
    scope =
      maybe_to_atom(e(attrs, "scope", nil))
      |> debug("scope")

    set = if disabled?, do: :disabled

    with {:ok, settings} <-
           Bonfire.Common.Settings.put([extension, :modularity], set,
             scope: scope,
             socket: socket
           ) do
      # generate an updated reverse router based on extensions that are enabled/disabled
      if scope == :instance, do: Bonfire.Common.Extend.generate_reverse_router!()

      {
        :noreply,
        socket
        |> maybe_assign_context(settings)
        |> assign_flash(:info, "Extension toggled :-)")
        #  |> redirect_to(current_url(socket))
      }
    end
  end

  def maybe_assign_input_value_from_keys(assigns) do
    assigns
    |> update(:input, fn custom_input ->
      custom_input || input_name(assigns.keys)
    end)
    |> maybe_load_setting_value()
  end

  @doc """
  For controls with no placeholder to hint at an inherited value (select, radios, toggle): with no value of this scope's own, show the parent scope's `:inherited_value` (from `maybe_assign_input_value_from_keys/1`) as chosen, rather than the first option or the off state.

      iex> show_inherited_value(%{current_value: nil, inherited_value: true})
      %{current_value: true, inherited_value: true}

      iex> show_inherited_value(%{current_value: false, inherited_value: true})
      %{current_value: false, inherited_value: true}

      iex> show_inherited_value(%{current_value: nil})
      %{current_value: nil}
  """
  def show_inherited_value(assigns) do
    if is_nil(assigns[:current_value]),
      do: Map.put(assigns, :current_value, assigns[:inherited_value]),
      else: assigns
  end

  defp maybe_load_setting_value(%{current_value: :load_from_settings} = assigns) do
    scope = assigns[:scope]
    scoped_opts = scoped(scope, assigns[:__context__])

    # For instance scope, return the merged value as-is (no higher scope to leak)
    if scope in [:instance, "instance"] do
      value =
        Bonfire.Common.Settings.__get__(
          assigns.keys,
          assigns[:default_value],
          scoped_opts
        )

      Map.put(assigns, :current_value, value)
    else
      # For user/account scope: fetch only this scope's own value
      own_opts =
        Utils.to_options(scoped_opts)
        |> Keyword.put(:one_scope_only, true)

      own_value =
        Bonfire.Common.Settings.__get__(assigns.keys, nil, own_opts)

      if not is_nil(own_value) do
        assigns
        |> Map.put(:current_value, own_value)
        |> Map.put(:has_own_value, true)
      else
        # Check if a parent scope has a value
        inherited =
          Bonfire.Common.Settings.__get__(assigns.keys, nil, scoped_opts)

        if not is_nil(inherited) do
          assigns
          |> Map.put(:current_value, nil)
          |> Map.put(
            :placeholder,
            l("A default value is already provided. Enter your own to override it.")
          )
          # for a control with no placeholder to show it in, like a select, which would otherwise show its first option as if it were chosen
          |> Map.put(:inherited_value, inherited)
          |> Map.put(:has_own_value, false)
        else
          assigns
          |> Map.put(:current_value, assigns[:default_value])
          |> Map.put(:has_own_value, false)
        end
      end
    end
  end

  defp maybe_load_setting_value(assigns), do: assigns

  def scoped(scope, context) do
    case scope do
      s when s in [:account, "account"] ->
        current_account_or_id(context)

      s when s in [:instance, "instance"] ->
        context[:instance_settings] || [scope: :instance]

      _ ->
        current_user(context)
    end
  end

  @doc "A text control's DOM id: its `id` if given, else one made from its scope and input name, so the setting's name can be its `<label>`."
  def input_id(%{id: id}) when not is_nil(id) and id != false, do: id

  def input_id(assigns),
    do:
      "setting_" <>
        String.replace("#{assigns[:scope]}_#{assigns[:input]}", ~r/[^A-Za-z0-9]+/, "_")

  # a language chosen in settings applies to the rest of this page at once, whichever control saved it: `set_locale`, or a generated row, whose keys start with the extension's name (`Bonfire.Common.Config.keys_tree/1`)
  defp maybe_put_locale(attrs) do
    case e(attrs, "Elixir.Bonfire.Common.Localise.Cldr", "default_locale", nil) ||
           e(
             attrs,
             "bonfire_common",
             "Elixir.Bonfire.Common.Localise.Cldr",
             "default_locale",
             nil
           ) do
      locale when is_binary(locale) and locale != "" ->
        Bonfire.Common.Localise.put_locale(locale)
        |> debug("set current UI locale")

      _ ->
        nil
    end
  end

  def input_name(keys) when is_list(keys) or is_map(keys) do
    keys
    |> debug("input")
    # |> List.wrap()
    |> Enum.with_index()
    |> Enum.map(fn
      {key, 0} ->
        "#{key}"

      {key, _} when is_atom(key) or is_binary(key) ->
        "[#{key}]"

      {other, _} ->
        error(other, "dunno how to handle this key part")
        ""
    end)
    |> debug("output")

    # |> Enum.reverse() |> Enum.reduce(& "#{&1}[#{&2}]")
  end

  def input_name(keys), do: List.wrap(keys) |> input_name()
end
