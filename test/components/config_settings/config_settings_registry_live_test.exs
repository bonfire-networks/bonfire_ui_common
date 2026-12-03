defmodule Bonfire.UI.Common.ConfigSettingsRegistryLiveTest do
  @moduledoc "An admin filters the config and settings registry by typing a search term."
  use Bonfire.UI.Common.ConnCase, async: false
  @moduletag :ui

  @url "/settings/instance/config_settings_registry"
  @form ~s(form[phx-change="search"])

  setup do
    account = fake_account!()
    admin = fake_admin!(account)
    {:ok, conn: conn(user: admin, account: account)}
  end

  test "typing a search term filters the registry", %{conn: conn} do
    {:ok, view, _html} = live(conn, @url)

    # the registry is shown before searching
    assert has_element?(view, @form)

    html =
      view |> form(@form, %{"search" => %{"term" => "zzz_no_such_key_zzz"}}) |> render_change()

    assert html =~ "No settings keys found matching your search."
  end
end
