defmodule Bonfire.UI.Common.ClientTimezonePlugTest do
  @moduledoc "A request from a browser that has stored its time zone in the `timezone` cookie (which a guest's browser sends too, with no session or LiveView socket) has it as `client_timezone`, the same assign a connected LiveView gets, when it is a real zone."
  use Bonfire.UI.Common.ConnCase, async: true
  @moduletag :ui

  alias Bonfire.UI.Common.Plugs.ClientTimezonePlug

  defp zone_after(conn, cookie) do
    conn =
      if cookie, do: Plug.Test.put_req_cookie(conn, "timezone", cookie), else: conn

    ClientTimezonePlug.call(conn, []).assigns[:client_timezone]
  end

  test "a known zone in the cookie is the client's" do
    assert zone_after(conn(), "Europe/Paris") == "Europe/Paris"
  end

  test "a zone encoded as the browser does (`encodeURIComponent` in `bonfire_basic.js`) is read" do
    assert zone_after(conn(), "Europe%2FParis") == "Europe/Paris"
    assert zone_after(conn(), "Etc%2FGMT%2B3") == "Etc/GMT+3"
    assert zone_after(conn(), "Etc/GMT+3") == "Etc/GMT+3"
  end

  test "a cookie that can't be decoded gives none" do
    assert zone_after(conn(), "Europe%ZZParis") == nil
    assert zone_after(conn(), "%FF%FE") == nil
  end

  test "an unknown zone, an empty one, or no cookie gives none" do
    assert zone_after(conn(), "Mars/Olympus") == nil
    assert zone_after(conn(), "") == nil
    assert zone_after(conn(), nil) == nil
  end

  test "a zone already set is kept" do
    conn = conn() |> Plug.Conn.assign(:client_timezone, "Asia/Tokyo")
    assert zone_after(conn, "Europe/Paris") == "Asia/Tokyo"
  end

  test "a page saved for every guest is rendered without the zone of the one who asked, a signed-in viewer's keeps it" do
    zone_when_cacheable = fn session ->
      conn()
      |> Plug.Test.init_test_session(session)
      |> Plug.Test.put_req_cookie("timezone", "Europe/Paris")
      |> ClientTimezonePlug.call([])
      |> Bonfire.UI.Common.MaybeStaticGeneratorPlug.call([])
      |> then(& &1.assigns[:client_timezone])
    end

    assert zone_when_cacheable.(%{current_user_id: "01FAKEVSER00000000000000AA"}) ==
             "Europe/Paris"

    assert zone_when_cacheable.(%{}) == nil
  end
end
