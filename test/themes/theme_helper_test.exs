defmodule Bonfire.UI.Common.ThemeHelperTest do
  use Bonfire.UI.Common.DataCase, async: true

  alias Bonfire.Common.Settings
  alias Bonfire.Common.Settings.LiveHandler
  alias Bonfire.UI.Common.ThemeHelper

  doctest ThemeHelper, import: true

  describe "preview_ui_preset/2" do
    test "allows the Stream preview from the query string in development" do
      conn = Plug.Test.conn(:get, "/?ui_preset=stream")

      assert ThemeHelper.preview_ui_preset(conn, :dev) == "stream"
    end

    test "allows the Typographic preview from the query string in development" do
      conn = Plug.Test.conn(:get, "/?ui_preset=typographic")

      assert ThemeHelper.preview_ui_preset(conn, :dev) == "typographic"
      assert ThemeHelper.preview_ui_preset(conn, :prod) == nil
    end

    test "rejects preview presets outside development" do
      conn = Plug.Test.conn(:get, "/?ui_preset=stream")

      assert ThemeHelper.preview_ui_preset(conn, :prod) == nil
    end

    test "rejects presets that are not allow-listed" do
      conn = Plug.Test.conn(:get, "/?ui_preset=unknown")

      assert ThemeHelper.preview_ui_preset(conn, :dev) == nil
    end
  end

  describe "default_ui_preset/0 (the flavour or instance default)" do
    test "a preset configured for the instance beats the built-in default" do
      # stands in for a flavour's config; `Config.put` would leak app env into the other async tests
      Process.put([:bonfire, :ui, :theme, :ui_preset], "stream")

      assert ThemeHelper.default_ui_preset() == "stream"
      assert ThemeHelper.ui_preset(%{}) == "stream"
    end

    test "preserves an explicit Typographic instance default" do
      Process.put([:bonfire, :ui, :theme, :ui_preset], "typographic")

      assert ThemeHelper.default_ui_preset() == "typographic"
      assert ThemeHelper.ui_preset(%{}) == "typographic"
    end

    test "normalises a misconfigured preset to the built-in default" do
      Process.put([:bonfire, :ui, :theme, :ui_preset], "bogus")

      assert ThemeHelper.default_ui_preset() == "stream"
    end
  end

  describe "ui_preset/1 (the appearance setting)" do
    test "falls back to the flavour or instance default when the scope chose nothing" do
      assert ThemeHelper.ui_preset(%{}) == ThemeHelper.default_ui_preset()
    end

    test "returns a user's chosen preset" do
      user = fake_user!()
      chosen = non_default_ui_preset()

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :ui_preset], chosen,
                 current_user: user,
                 scope: :user
               )

      assert ThemeHelper.ui_preset(%{current_user: user}) == chosen
    end

    test "normalises atomised stored values (settings round-trip atoms on a warm VM)" do
      user = fake_user!()
      chosen = non_default_ui_preset()

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put(
                 [:ui, :theme, :ui_preset],
                 Map.fetch!(%{"stream" => :stream, "typographic" => :typographic}, chosen),
                 current_user: user,
                 scope: :user
               )

      assert ThemeHelper.ui_preset(%{current_user: user}) == chosen
    end

    test "normalises unknown values to the default" do
      user = fake_user!()

      # set in config: a save of an unknown preset is refused by the key's declared type, but config (and values saved before the declaration) can still hold one
      original = Bonfire.Common.Config.get([:ui, :theme, :ui_preset])
      on_exit(fn -> Bonfire.Common.Config.put([:ui, :theme, :ui_preset], original) end)
      Bonfire.Common.Config.put([:ui, :theme, :ui_preset], "bogus")

      assert ThemeHelper.ui_preset(%{current_user: user}) == "stream"
    end
  end

  # so a user-scoped choice stays distinguishable from the default under any flavour
  defp non_default_ui_preset do
    if ThemeHelper.default_ui_preset() == "stream", do: "typographic", else: "stream"
  end

  describe "icon_weight/1 (the icon style setting)" do
    test "pairs with the instance default preset when nothing chose a weight" do
      Process.put([:bonfire, :ui, :theme, :ui_preset], "stream")
      assert ThemeHelper.icon_weight(%{}) == "duotone"

      Process.put([:bonfire, :ui, :theme, :ui_preset], "typographic")
      assert ThemeHelper.icon_weight(%{}) == "fill"
    end

    test "follows a user's chosen preset when they chose no weight" do
      user = fake_user!()

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :ui_preset], "typographic",
                 current_user: user,
                 scope: :user
               )

      assert ThemeHelper.icon_weight(%{current_user: user}) == "fill"

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :ui_preset], "stream",
                 current_user: user,
                 scope: :user
               )

      assert ThemeHelper.icon_weight(%{current_user: user}) == "duotone"
    end

    test "a user's chosen weight wins over the preset pairing" do
      user = fake_user!()

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :ui_preset], "stream",
                 current_user: user,
                 scope: :user
               )

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :icon_weight], "light",
                 current_user: user,
                 scope: :user
               )

      assert ThemeHelper.icon_weight(%{current_user: user}) == "light"
    end

    test "an unknown stored weight falls back to the preset pairing" do
      user = fake_user!()

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :ui_preset], "typographic",
                 current_user: user,
                 scope: :user
               )

      # set in config: a save of an unknown icon weight is refused by the key's declared type, but config (and values saved before the declaration) can still hold one
      original = Bonfire.Common.Config.get([:ui, :theme, :icon_weight])
      on_exit(fn -> Bonfire.Common.Config.put([:ui, :theme, :icon_weight], original) end)
      Bonfire.Common.Config.put([:ui, :theme, :icon_weight], "bogus")

      assert ThemeHelper.icon_weight(%{current_user: user}) == "fill"
    end
  end

  describe "default_icon_weight/2 (what the settings form preselects)" do
    test "the instance scope pairs with the instance default preset" do
      Process.put([:bonfire, :ui, :theme, :ui_preset], "typographic")

      assert ThemeHelper.default_icon_weight(:instance, %{}) == "fill"
    end

    test "a user scope pairs with the user's effective preset" do
      user = fake_user!()

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :ui_preset], "stream",
                 current_user: user,
                 scope: :user
               )

      assert ThemeHelper.default_icon_weight(:user, %{current_user: user}) == "duotone"
    end
  end

  describe "resolve_theme_config/3" do
    test ":light is fixed and resolves to the light theme name" do
      assert %{mode: :fixed, theme: "lite"} =
               ThemeHelper.resolve_theme_config(:light, "lite", "drk")
    end

    test ":dark is fixed and resolves to the dark theme name" do
      assert %{mode: :fixed, theme: "drk"} =
               ThemeHelper.resolve_theme_config(:dark, "lite", "drk")
    end

    test ":custom is fixed on the configured dark/base theme" do
      assert %{mode: :fixed, theme: "drk"} =
               ThemeHelper.resolve_theme_config(:custom, "lite", "drk")
    end

    test ":system follows the device and exposes both theme names (dark = no-JS fallback)" do
      assert %{mode: :system, theme: "drk", light: "lite", dark: "drk"} =
               ThemeHelper.resolve_theme_config(:system, "lite", "drk")
    end

    test "a flavour with one theme (eg. Jacobin: :custom on \"jacobin\") is fixed on it whatever the device prefers" do
      assert %{mode: :fixed, theme: "jacobin"} =
               ThemeHelper.resolve_theme_config(:custom, "jacobin", "jacobin")
    end

    test "unknown preference falls back to a fixed dark theme" do
      assert %{mode: :fixed, theme: "drk"} =
               ThemeHelper.resolve_theme_config(:bogus, "lite", "drk")
    end
  end

  describe "theme_config/1 with no user settings (instance defaults)" do
    test "defaults to :system mode, with the dark theme as the no-JS/SSR fallback" do
      config = ThemeHelper.theme_config(%{})

      assert config.mode == :system
      assert config.theme == config.dark
      assert is_binary(config.light)
      assert is_binary(config.dark)
    end

    test "current_theme/1 returns the concrete fallback name from theme_config/1" do
      assert ThemeHelper.current_theme(%{}) == ThemeHelper.theme_config(%{}).theme
    end

    test "the instance default is :system, switching between the configured light and dark themes" do
      assert Settings.get([:ui, :theme, :preferred], nil, scope: :instance) in [:system, "system"]

      assert %{mode: :system, light: "light", dark: "dark"} = ThemeHelper.theme_config(%{})
    end

    test "a stale theme name (not in the themes lists) falls back to an existing theme" do
      Process.put([:bonfire, :ui, :theme, :instance_theme], "bonfire")
      Process.put([:bonfire, :ui, :theme, :instance_theme_light], "gone")

      assert %{mode: :system, theme: "dark", light: "light", dark: "dark"} =
               ThemeHelper.theme_config(%{})
    end

    test "a flavour theme listed for either mode is kept" do
      Process.put([:bonfire, :ui, :themes_light], ["flavour-light", "light"])
      Process.put([:bonfire, :ui, :themes_dark], ["dark"])
      # eg. a flavour that uses its one light theme for both modes
      Process.put([:bonfire, :ui, :theme, :instance_theme], "flavour-light")
      Process.put([:bonfire, :ui, :theme, :instance_theme_light], "flavour-light")

      assert %{light: "flavour-light", dark: "flavour-light"} = ThemeHelper.theme_config(%{})
    end
  end

  describe "theme_config/1 with user theme settings" do
    test "uses the user's configured light theme when light mode is active" do
      # an existing theme: unlisted names fall back to a listed one
      Process.put([:bonfire, :ui, :themes_light], ["light", "user-light"])
      user = fake_user!()

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :preferred], :light,
                 current_user: user,
                 scope: :user
               )

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :instance_theme_light], "user-light",
                 current_user: user,
                 scope: :user
               )

      config = ThemeHelper.theme_config(%{current_user: user})

      assert config.mode == :fixed
      assert config.light == "user-light"
      assert config.theme == "user-light"
    end
  end

  describe "put_theme handler" do
    test "normalises an atomised user light theme before pushing it" do
      user = fake_user!()

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :preferred], :light,
                 current_user: user,
                 scope: :user
               )

      socket = %Phoenix.LiveView.Socket{
        assigns: %{
          __changed__: %{},
          __context__: %{current_user: user},
          current_user: user,
          flash: %{}
        }
      }

      assert {:noreply, socket} =
               LiveHandler.handle_event(
                 "put_theme",
                 %{
                   "keys" => "ui:theme:instance_theme_light",
                   "values" => "light",
                   "scope" => "user"
                 },
                 socket
               )

      config = ThemeHelper.theme_config(socket)

      assert config.mode == :fixed
      assert config.light == "light"
      assert config.theme == "light"
    end
  end

  describe "custom_theme_style/1 with no user (instance default)" do
    test "returns an empty string when the active theme is not :custom" do
      # instance default preference is :system, so no custom palette is emitted
      assert ThemeHelper.custom_theme_style(%{}) == ""
    end
  end

  describe "custom_theme_style/1 with a user's own custom theme" do
    test "emits only the user's own palette when they chose :custom" do
      user = fake_user!()

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :preferred], :custom,
                 current_user: user,
                 scope: :user
               )

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put_raw([:ui, :theme, :custom, "color-primary"], "#abcdef",
                 current_user: user,
                 scope: :user
               )

      style = ThemeHelper.custom_theme_style(%{current_user: user})
      assert style =~ "--color-primary: #abcdef;"
    end

    test "emits nothing when the user chose a fixed non-custom mode" do
      user = fake_user!()

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :preferred], :light,
                 current_user: user,
                 scope: :user
               )

      assert ThemeHelper.custom_theme_style(%{current_user: user}) == ""
    end
  end

  describe "own_theme_preference/1" do
    test "is nil for a scope with no theme choice of its own (follows the instance)" do
      assert ThemeHelper.own_theme_preference(nil) == nil
      assert ThemeHelper.own_theme_preference(fake_user!()) == nil
    end

    test "returns the mode the scope explicitly chose" do
      user = fake_user!()

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :preferred], :dark,
                 current_user: user,
                 scope: :user
               )

      assert ThemeHelper.own_theme_preference(user) == :dark
    end

    test "reads the scope's own choice even when its settings assoc isn't preloaded" do
      user = fake_user!()

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :preferred], :dark,
                 current_user: user,
                 scope: :user
               )

      # a user struct with the same id but the settings assoc NOT loaded (as would come
      # from a bare fetch) must still resolve to the stored choice, not to :instance_default
      unloaded = struct(Bonfire.Data.Identity.User, id: user.id)
      assert %Ecto.Association.NotLoaded{} = unloaded.settings

      assert ThemeHelper.own_theme_preference(unloaded) == :dark
    end
  end

  describe "reset_theme handler (Follow instance theme)" do
    test "deletes the user's own mode + theme names so instance defaults apply again" do
      user = fake_user!()

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :preferred], :light,
                 current_user: user,
                 scope: :user
               )

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :instance_theme_light], "user-light",
                 current_user: user,
                 scope: :user
               )

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :instance_theme], "user-dark",
                 current_user: user,
                 scope: :user
               )

      socket = %Phoenix.LiveView.Socket{
        assigns: %{
          __changed__: %{},
          __context__: %{current_user: user},
          current_user: user,
          flash: %{}
        }
      }

      assert {:noreply, socket} =
               LiveHandler.handle_event("reset_theme", %{"scope" => nil}, socket)

      # resolves exactly as if the user had no settings at all (instance defaults);
      # in particular the sequential deletes must not resurrect each other's keys
      assert ThemeHelper.theme_config(socket) == ThemeHelper.theme_config(%{})

      user = Bonfire.Common.Utils.current_user(socket)
      assert ThemeHelper.own_theme_preference(user) == nil

      assert Settings.__get__([:ui, :theme, :instance_theme], nil,
               current_user: user,
               one_scope_only: true
             ) == nil

      assert Settings.__get__([:ui, :theme, :instance_theme_light], nil,
               current_user: user,
               one_scope_only: true
             ) == nil
    end

    test "keeps the user's saved custom palette for when they pick :custom again" do
      user = fake_user!()

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :preferred], :custom,
                 current_user: user,
                 scope: :user
               )

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put_raw([:ui, :theme, :custom, "color-primary"], "#abcdef",
                 current_user: user,
                 scope: :user
               )

      socket = %Phoenix.LiveView.Socket{
        assigns: %{
          __changed__: %{},
          __context__: %{current_user: user},
          current_user: user,
          flash: %{}
        }
      }

      assert {:noreply, socket} =
               LiveHandler.handle_event("reset_theme", %{"scope" => nil}, socket)

      user = Bonfire.Common.Utils.current_user(socket)
      assert ThemeHelper.own_theme_preference(user) == nil

      # palette not applied while following the instance default…
      assert ThemeHelper.custom_theme_style(%{current_user: user}) == ""

      # …but kept: picking :custom again brings it back without recreating it
      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :preferred], :custom,
                 current_user: user,
                 scope: :user
               )

      assert ThemeHelper.custom_theme_style(%{current_user: user}) =~
               "--color-primary: #abcdef;"
    end
  end

  describe "custom_theme_key/1" do
    test "instance scope maps to the :custom_instance key (atom or string)" do
      assert ThemeHelper.custom_theme_key(:instance) == :custom_instance
      assert ThemeHelper.custom_theme_key("instance") == :custom_instance
    end

    test "user and any other scope map to the :custom key" do
      assert ThemeHelper.custom_theme_key(:user) == :custom
      assert ThemeHelper.custom_theme_key("user") == :custom
      assert ThemeHelper.custom_theme_key(nil) == :custom
    end
  end

  describe "accent/1" do
    test "is nil, the theme's own primary, when no scope chose one" do
      assert ThemeHelper.accent(%{current_user: fake_user!()}) == nil
    end

    test "returns a user's chosen accent, also when settings round-trip it as an atom" do
      user = fake_user!()

      assert {:ok, %{__context__: %{current_user: user}}} =
               Settings.put([:ui, :theme, :accent], :ember, current_user: user, scope: :user)

      assert ThemeHelper.accent(%{current_user: user}) == "ember"
    end

    test "reads an unknown accent as none" do
      user = fake_user!()

      # set in config: a save of an unknown accent is refused by the key's declared type, but config (and values saved before the declaration) can still hold one
      original = Bonfire.Common.Config.get([:ui, :theme, :accent])
      on_exit(fn -> Bonfire.Common.Config.put([:ui, :theme, :accent], original) end)
      Bonfire.Common.Config.put([:ui, :theme, :accent], "neon")

      assert ThemeHelper.accent(%{current_user: user}) == nil
    end

    test "a save of an unknown accent is refused" do
      user = fake_user!()

      assert {:error, message} =
               Settings.put([:ui, :theme, :accent], "neon", current_user: user, scope: :user)

      assert message =~ "Accent"
    end
  end
end
