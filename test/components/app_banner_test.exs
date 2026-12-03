defmodule Bonfire.UI.Common.AppBannerTest do
  @moduledoc "The bottom card offering what this device can still do (reload into a new version, install the app, and rows from other extensions), as the layout mounts it on every page."
  # not async: the static manifest is endpoint-wide config, and these tests replace it
  use Bonfire.UI.Common.ConnCase, async: false
  @moduletag :ui

  @banner "#app-banner"
  @reload_row "[data-app-banner-reload]"
  @install_row "[data-app-banner-install-row]"

  # what `mix phx.digest` gives the server after a deploy: the main bundle at its new digest
  @latest %{"assets/bonfire_live.js" => "assets/bonfire_live-new.js"}

  setup do
    endpoint = Config.endpoint_module()
    previous = endpoint.config(:cache_static_manifest_latest)
    Phoenix.Config.put(endpoint, :cache_static_manifest_latest, @latest)
    on_exit(fn -> Phoenix.Config.put(endpoint, :cache_static_manifest_latest, previous) end)

    user = fake_user!()
    {:ok, conn: conn(user: user, account: user.account)}
  end

  # a tab sends the assets it loaded when it (re)connects
  defp dashboard(conn, tracked) do
    {:ok, view, _html} =
      conn
      |> put_connect_params(%{"_track_static" => ["http://localhost/" <> tracked <> "?vsn=d"]})
      |> live("/dashboard")

    view
  end

  describe "pages with no profile selected" do
    # the hook's events need a user, so on an account-only page (eg. creating a profile) they bounced the account to the login page
    test "don't mount the banner" do
      account = fake_account!()
      {:ok, view, _html} = live(conn(account: account), "/create-user")

      assert has_element?(view, "#create-user-form")
      refute has_element?(view, @banner)
    end
  end

  describe "reload row" do
    test "stays away in a tab running the current assets", %{conn: conn} do
      view = dashboard(conn, "assets/bonfire_live-new.js")

      assert has_element?(view, @banner)
      refute has_element?(view, @reload_row)
    end

    test "shows in a tab still running the assets from before a deploy", %{conn: conn} do
      view = dashboard(conn, "assets/bonfire_live-old.js")

      assert has_element?(view, "#{@reload_row} button[data-app-banner-reload-button]")
    end
  end

  describe "install row" do
    test "shows once the hook says this device can install, and goes when it says not", %{
      conn: conn
    } do
      view = dashboard(conn, "assets/bonfire_live-new.js")
      refute has_element?(view, @install_row)

      view |> element(@banner) |> render_hook("rows", %{"install" => true})
      assert has_element?(view, "#{@install_row} button[data-app-banner-install]")

      view |> element(@banner) |> render_hook("rows", %{})
      refute has_element?(view, @install_row)
    end

    test "shows the Share menu steps instead of a button on iOS", %{conn: conn} do
      view = dashboard(conn, "assets/bonfire_live-new.js")

      view |> element(@banner) |> render_hook("rows", %{"install" => true, "ios" => true})

      assert has_element?(view, @install_row, "Add to Home Screen")
      refute has_element?(view, "#{@install_row} button[data-app-banner-install]")
    end
  end
end
