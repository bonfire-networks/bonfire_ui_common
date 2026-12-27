defmodule Bonfire.UI.Common.Plugs.ClientTimezonePlug do
  @moduledoc """
  Sets `client_timezone` in the conn's assigns from the `timezone` cookie that the browser keeps up to date (`bonfire_basic.js`), when it names a real zone (`Bonfire.UI.Common.LivePlugs.Helpers.known_timezone/1`, which also reads the zone a connected LiveView sends), and when no zone is set already. It is how a controller, and the first (not connected) render of a LiveView page, know the zone of a guest, who has no LiveView socket (`Bonfire.UI.Common.LivePlugs.Helpers` puts it in the context).

  Limitation: guest pages that can be saved and served to every guest (those behind `Bonfire.UI.Common.MaybeStaticGeneratorPlug`, eg. the home page and posts) are rendered without it, as the saved copy would show one visitor's zone to the others. A browser that has not stored its cookie yet (its first page on the instance) has none either.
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

  # the browser encodes it (`Europe%2FParis`), and Plug leaves cookies encoded
  defp known(zone) when is_binary(zone),
    do: zone |> URI.decode() |> Bonfire.UI.Common.LivePlugs.Helpers.known_timezone()

  defp known(_), do: nil
end
