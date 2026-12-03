defmodule Bonfire.UI.Common.RawCodeController do
  use Bonfire.UI.Common.Web, :controller

  # only these folders and file types are served: `Extend.file_code/1` reads any path it is given, so anything else (eg. config) would be readable through these routes
  @source_dirs ["extensions", "forks", "deps"]
  @source_types ~w(.ex .exs .sface .heex .js .css .md)
  @doc_types ~w(.html .css .js .md .json .txt .woff .woff2 .ttf .png .svg .ico)

  def docs(conn, %{"path" => path}) do
    if safe_path?(path, @doc_types, index_ok: true),
      do: serve(conn, ["docs", "exdoc"] ++ path, true),
      else: not_found(conn)
  end

  def docs(conn, _params) do
    conn
    |> send_resp(404, "Docs not found")
    |> halt()
  end

  def code(conn, %{"path" => [dir | _] = path}) when dir in @source_dirs do
    if safe_path?(path, @source_types),
      do: serve(conn, path, false),
      else: not_found(conn)
  end

  def code(conn, _params), do: not_found(conn)

  # each segment is a plain name: no `.`, `..` or separators (Plug decodes `%2F` within a segment), and the file is of an allowed type (a docs folder may be asked for, and gets its `index.html`)
  defp safe_path?(path, types, opts \\ []) do
    Enum.all?(path, fn segment ->
      segment not in ["", ".", ".."] and not String.contains?(segment, ["/", "\\", <<0>>])
    end) and
      (Path.extname(List.last(path)) in types or
         (opts[:index_ok] == true and Path.extname(List.last(path)) == ""))
  end

  defp not_found(conn) do
    conn
    |> send_resp(404, "File not found")
    |> halt()
  end

  defp serve(conn, path, try_index?) do
    debug(path)

    path_str = Path.join(path)

    with {:ok, raw} <- Bonfire.Common.Extend.file_code(path_str) do
      raw = Bonfire.Common.Extend.return_file(raw)

      conn
      |> put_resp_content_type(content_type(path_str, raw))
      |> Plug.Conn.send_resp(200, raw)
      |> halt()
    else
      _ ->
        if try_index? and List.last(path) != "index.html" do
          serve(conn, path ++ ["index.html"], false)
        else
          not_found(conn)
        end
    end
  end

  # MIME doesn't know source types like `.ex` or `.sface` and answers "application/octet-stream", which makes browsers download the file rather than show it
  defp content_type(path_str, raw) do
    case MIME.from_path(path_str) do
      "application/octet-stream" ->
        if String.valid?(raw), do: "text/plain", else: "application/octet-stream"

      type ->
        type
    end
  end

  # TODO: delete, replaced by `serve/3` above, which only serves the allowed folders and file types
  # def code(conn, %{"path" => path} = params) do
  #   # url = Path.join(["/"] ++ List.wrap(path))
  #   debug(path)
  #
  #   path_str = Path.join(path)
  #
  #   with {:ok, raw} <- Bonfire.Common.Extend.file_code(path_str) do
  #     # public_url = Path.join(["/", Bonfire.UI.Common.StaticGenerator.base_path(), url])
  #
  #     raw = Bonfire.Common.Extend.return_file(raw)
  #
  #     conn
  #     |> put_resp_content_type(
  #       MIME.from_path(path_str)
  #       # this never ran: `MIME.from_path/1` never returns nil (it falls back to "application/octet-stream")
  #       # ||
  #       #   cond do
  #       #     String.ends_with?(path_str, ".js") -> "text/javascript"
  #       #     String.ends_with?(path_str, ".css") -> "text/css"
  #       #     String.ends_with?(path_str, ".html") -> "text/html"
  #       #     String.ends_with?(path_str, [".woff", ".woff2"]) -> "application/x-font-woff"
  #       #     is_binary(raw) -> "text/plain"
  #       #     true -> "application/octet-stream"
  #       #   end
  #     )
  #     |> Plug.Conn.send_resp(200, raw)
  #     |> halt()
  #   else
  #     _ ->
  #       if List.last(path) != "index.html" do
  #         code(conn, Map.put(params, "path", path ++ ["index.html"]))
  #       else
  #         conn
  #         |> send_resp(404, "File not found")
  #         |> halt()
  #       end
  #   end
  # end
end
