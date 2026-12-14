defmodule Bonfire.UI.Common.Plugs.ClientTimezonePlug do
  @moduledoc """
  Sets `client_timezone` in the conn's assigns from the `timezone` cookie that the browser keeps up to date (`bonfire_basic.js`), when it names a real zone (`Bonfire.UI.Common.LivePlugs.Helpers.known_timezone/1`, which also reads the zone a connected LiveView sends), and when no zone is set already. It is how a controller, which has no LiveView socket, knows the zone of a guest.

  Limitation: only the conn's assigns get it, so the first (not connected) render of a LiveView page, which reads the session and not the conn's assigns, still doesn't know it, as before.
  """
  import Plug.Conn

  def init(opts), do: opts

  def call(%{assigns: %{client_timezone: zone}} = conn, _opts) when is_binary(zone), do: conn

  def call(conn, _opts) do
    case conn |> fetch_cookies() |> Map.get(:cookies) |> Map.get("timezone") |> known() do
      nil -> conn
      zone -> assign(conn, :client_timezone, zone)
    end
  end

  defp known(zone), do: Bonfire.UI.Common.LivePlugs.Helpers.known_timezone(zone)
end
