defmodule Bonfire.UI.Common.StaticFallbackController do
  use Bonfire.UI.Common.Web, :controller

  alias Bonfire.UI.Common.StaticGenerator

  def fallback(conn, %{"path" => path} = _params) do
    url = Path.join(["/"] ++ List.wrap(path))

    cond do
      # bots probe random paths here: answer before rendering anything
      not StaticGenerator.generatable?(url) ->
        debug(url, "not a path configured for static generation")
        not_found(conn)

      match?(%{error: _}, StaticGenerator.generate(url)) ->
        error(url, "Could not generate static file")
        not_found(conn)

      true ->
        public_url = Path.join(["/", StaticGenerator.base_path(), url])

        info(
          public_url,
          "static page was generated, now serving the static assets at this URL"
        )

        conn
        |> redirect_to(public_url)
        |> halt()
    end
  end

  def fallback(conn, _params) do
    error("static page does not exist")
    not_found(conn)
  end

  defp not_found(conn) do
    conn
    |> send_resp(404, "Page not found")
    |> halt()
  end
end
