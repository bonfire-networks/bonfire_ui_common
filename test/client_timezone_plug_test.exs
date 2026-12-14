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

  test "an unknown zone, an empty one, or no cookie gives none" do
    assert zone_after(conn(), "Mars/Olympus") == nil
    assert zone_after(conn(), "") == nil
    assert zone_after(conn(), nil) == nil
  end

  test "a zone already set is kept" do
    conn = conn() |> Plug.Conn.assign(:client_timezone, "Asia/Tokyo")
    assert zone_after(conn, "Europe/Paris") == "Asia/Tokyo"
  end
end
