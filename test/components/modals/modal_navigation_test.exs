defmodule Bonfire.UI.Common.ModalNavigationTest do
  use Bonfire.UI.Common.ConnCase, async: false
  @moduletag :ui

  test "an open modal closes when a link patches the page to another path, and stays open on a redraw" do
    conn(user: fake_user!())
    |> visit("/notifications")
    |> wait_async()
    |> PhoenixTest.unwrap(fn view ->
      Bonfire.UI.Common.ReusableModalLive.set([show: true], nil, pid: view.pid)
      send(view.pid, {:assign_global, %{redrawn: true}})
      Phoenix.LiveViewTest.render(view)
    end)
    |> assert_has("#modal.modal-open")
    |> click_link("#notification-filters a[href='/notifications/mentions']", "")
    |> assert_path("/notifications/mentions")
    |> refute_has("#modal.modal-open")
  end
end
