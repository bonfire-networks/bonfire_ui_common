defmodule Bonfire.UI.Common.LiveHandlers.GracefulDegradation.Controller do
  use Bonfire.UI.Common.Web, :controller
  alias Bonfire.UI.Common.LiveHandlers

  def call(%{params: params} = conn, _) do
    with %{} = assigns <-
           handle_fallback(handler_from_params(params), params, conn) do
      conn = assigns[:conn] || conn
      locations = Plug.Conn.get_resp_header(conn, "location")

      if is_list(locations) and length(locations) > 0 do
        halt(conn)
      else
        conn
        |> put_view(Bonfire.UI.Common.BasicView)
        |> render("fallback.html", assigns)
      end
    end
  end

  defp handler_from_params(%{"live_handler" => module, "action" => action})
       when is_binary(action) do
    {module, action}
  end

  defp handler_from_params(%{"live_handler" => module}) do
    module
  end

  def handle_fallback(action, attrs, conn) do
    # Promote session-like params (originating from <meta name="session-param-*"> tags)
    # into conn assigns so LiveHandlers can access them via current_params in __context__.
    conn =
      Plug.Conn.assign(
        conn,
        :__context__,
        Map.merge(
          conn.assigns[:__context__] || %{},
          %{current_params: attrs}
        )
      )

    with {:noreply, conn} <-
           LiveHandlers.handle_event(action, attrs, conn, __MODULE__)
           |> debug() do
      flash = Phoenix.Flash.get(conn.assigns.flash, :error)
      msg = flash || Phoenix.Flash.get(conn.assigns.flash, :info)

      %{
        conn: conn,
        title: msg,
        body:
          l(
            "This feature usually requires JavaScript, but the app attempted to do what was expected anyway. Did it not work for you? Feedback is welcome! "
          )
      }
    end
  end
end
