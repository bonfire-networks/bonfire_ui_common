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
    |> assert_has("#{tiles} a", text: "Home", timeout: 1_000)
    |> assert_has("#{tiles} a", text: "Feeds")
    # the short label, on the tile only
    |> assert_has("#{tiles} a", text: "Messages")
    |> assert_has("#{tiles} a[aria-current='page']", text: "Notifications", count: 1)
  end
end
