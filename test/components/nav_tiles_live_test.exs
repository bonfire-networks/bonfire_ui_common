defmodule Bonfire.UI.Common.NavTilesLiveTest do
  use Bonfire.UI.Common.ConnCase, async: false
  @moduletag :ui

  use Bonfire.Common.Settings

  doctest Bonfire.UI.Common.NavTilesLive, import: true

  test "with Tiles chosen, the sidebar shows the nav as tiles, the current page's marked" do
    account = fake_account!()
    me = fake_user!(account)
    {:ok, _} = Settings.put([:ui, :nav_layout], "tiles", current_user: me)
    me = Bonfire.Me.Users.get_current(me.id)

    # the sticky nav's, not the layout skeleton's copy (hidden, inert) which has the same tiles
    tiles = "[data-id='nav_sidebar_sticky_items'] [data-role='nav_tiles']"

    conn(user: me, account: account)
    |> visit("/notifications")
    |> assert_has("#{tiles} li:first-child a", text: "Feeds", timeout: 1_000)
    # Feeds takes its place
    |> refute_has("#{tiles} a", text: "Home")
    # the short label, on the tile only
    |> assert_has("#{tiles} a", text: "Messages")
    |> assert_has("#{tiles} a[aria-current='page']", text: "Notifications", count: 1)
    # with no Home tile, the user menu is the way to the dashboard on desktop
    |> assert_has("#user_more_menu_links a[href='/dashboard']", text: "Home")
  end
end
