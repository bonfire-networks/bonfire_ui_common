defmodule Bonfire.UI.Common.SettingsModuleNavTest do
  @moduledoc """
  `SettingsModule.modules_nav/1` and `nav/0` list the settings nav entries that modules declare. A module that declares only a settings component (no nav) has no entry in the nav, and is skipped without any warning or notice.
  """
  use ExUnit.Case, async: false
  @moduletag :ui

  import ExUnit.CaptureLog

  alias Bonfire.UI.Common.SettingsModule

  defmodule WithNav do
    def declared_settings_nav, do: %{name: "With nav", module: __MODULE__, type: :component}
  end

  defmodule WithLinks do
    def declared_settings_nav,
      do: [%{name: "Link one", type: :link}, %{name: "Link two", type: :link}]
  end

  defmodule ComponentOnly do
    def declared_component, do: %{name: "Component only", module: __MODULE__}
  end

  defp logged(fun), do: capture_log([level: :debug], fun) |> String.replace(~r/\e\[[0-9;]*m/, "")

  describe "modules_nav/1" do
    test "lists the nav of a module that declares one" do
      assert [%{name: "With nav", module: WithNav}] = SettingsModule.modules_nav([WithNav])
    end

    test "skips a component-only module quietly, leaving no `true` in the list" do
      log =
        logged(fn ->
          send(self(), {:result, SettingsModule.modules_nav([ComponentOnly, WithNav])})
        end)

      assert_received {:result, [%{name: "With nav"}] = nav}
      refute true in nav
      refute log =~ "declared_settings_nav"
      refute log =~ "no settings module declared"
    end

    test "a list holding only component-only modules gives an empty nav" do
      assert [] == SettingsModule.modules_nav([ComponentOnly])
    end

    test "adds the props to the nav of a `{module, props}` entry" do
      assert [%{name: "With nav", props: %{a: 1}}] =
               SettingsModule.modules_nav([{WithNav, %{a: 1}}])

      assert [[%{name: "Link one", props: %{a: 1}}, %{name: "Link two", props: %{a: 1}}]] =
               SettingsModule.modules_nav([{WithLinks, %{a: 1}}])
    end

    test "skips a `{module, props}` entry of a component-only module without raising or warning" do
      log =
        logged(fn ->
          send(self(), {:result, SettingsModule.modules_nav([{ComponentOnly, %{a: 1}}, WithNav])})
        end)

      assert_received {:result, [%{name: "With nav"}]}
      refute log =~ "declared_settings_nav"
      refute log =~ "no settings module declared"
    end
  end

  describe "nav/0" do
    test "lists nav entries only, with no warning for the component-only modules" do
      log = logged(fn -> send(self(), {:result, SettingsModule.nav()}) end)

      assert_received {:result, nav}
      assert is_list(nav)
      refute Enum.any?(nav, &(is_boolean(&1) or is_nil(&1)))
      refute log =~ "declared_settings_nav"
      refute log =~ "no settings module declared"
    end
  end
end
