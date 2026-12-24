defmodule Bonfire.UI.Common.GuestBoardLiveTest do
  use Bonfire.UI.Common.ConnCase, async: false

  # the board's own helpers (link targets, sheet widths, layout assigns)
  doctest Bonfire.UI.Common.GuestBoardLive

  # on the Code of conduct, which is on the board in every flavour, and on the static render: a guest has no LiveView socket
  test "only links People when the directory is visible to guests" do
    Process.put([:bonfire_ui_me, Bonfire.UI.Me.UsersDirectoryLive, :show_to], :users)

    conn()
    |> get_conn_render("/conduct?cache=skip")
    |> assert_has("#guest-board-nav a[href='/about']")
    |> refute_has("#guest-board-nav a[href='/users']")

    Process.put([:bonfire_ui_me, Bonfire.UI.Me.UsersDirectoryLive, :show_to], :guests)

    conn()
    |> get_conn_render("/conduct?cache=skip")
    |> assert_has("#guest-board-nav a[href='/users']", text: "People")
  end
end
