defmodule Bonfire.UI.Common.MaybePlausibleProxyPlug do
  @moduledoc """
  Proxies the Plausible analytics script and `/api/event` endpoint when enabled via the `:bonfire_ui_common, :plausible_proxy` config (see `Bonfire.UI.Common.RuntimeConfig`). The script is cached for an hour.

  Re-implemented instead of delegating to `PlausibleProxy.Plug`: that library forwards all of Plausible's upstream response headers (including `Content-Length`), which combined with the one Plug/Cowboy sets produces a duplicate `Content-Length`. A strict reverse proxy (e.g. Traefik) rejects that as invalid and returns `502`. Here we forward only safe headers.
  """
  @behaviour Plug

  require Logger
  import Plug.Conn

  # via the Tesla-based `Bonfire.Common.HTTP` (not HTTPoison directly) so tests can use `Tesla.Mock`
  # for the default suite AND hit the real upstream for the `:live_federation` integration test
  alias Bonfire.Common.HTTP

  @plausible_base "https://plausible.io"
  @default_local_path "/js/plausible_script.js"
  @default_script_path "/js/script.js"
  @default_remote_ip_headers ["fly-client-ip", "x-real-ip"]
  @forwardable ~w(content-type cache-control x-content-type-options)
  # a script change made in Plausible's site settings reaches visitors within this time
  @script_cache_ttl to_timeout(hour: 1)

  def init(opts), do: opts

  def call(conn, _opts) do
    config = Application.get_env(:bonfire_ui_common, :plausible_proxy, [])
    if config[:enabled], do: maybe_proxy(conn, config), else: conn
  end

  defp maybe_proxy(%{request_path: path} = conn, config) do
    cond do
      path == (config[:local_path] || @default_local_path) -> serve_script(conn, config)
      path == "/api/event" -> proxy_event(conn, config)
      true -> conn
    end
  end

  defp serve_script(conn, config) do
    url =
      "#{config[:base_domain] || @plausible_base}#{config[:script_path] || @default_script_path}"

    # cached, so page loads don't wait on the analytics server; no SSRF check because the admin configures this server, and it may be on a private address
    case HTTP.get_cached_body(url,
           expire: @script_cache_ttl,
           request_options: [ssrf_check: false]
         ) do
      body when is_binary(body) ->
        conn
        |> put_resp_header("content-type", "application/javascript")
        # browsers keep the script for as long as this cache does
        |> put_resp_header("cache-control", "public, max-age=#{div(@script_cache_ttl, 1_000)}")
        |> send_resp(200, body)
        |> halt()

      nil ->
        # falls through to the router's 404; get_cached_body logs the failure
        conn
    end
  end

  defp proxy_event(conn, config) do
    # forward the payload verbatim: newer scripts send events (e.g. "engagement")
    # with extra required fields (sd/e) that Plausible 400s on if stripped
    with {:ok, body, conn} <- read_body(conn),
         {:ok, _payload} <- Jason.decode(body),
         remote_ip = determine_ip_address(conn, config),
         headers = build_headers(conn, [{"Content-Type", "application/json"}], remote_ip),
         {:ok, resp} <-
           HTTP.post("#{config[:base_domain] || @plausible_base}/api/event", body, headers,
             ssrf_check: false
           ) do
      conn
      |> forward_safe_headers(resp.headers)
      |> send_resp(resp.status, resp.body)
      |> halt()
    else
      error ->
        Logger.warning("PlausibleProxy: failed to proxy event: #{inspect(error)}")
        conn |> send_resp(502, "Reverse Proxy failed") |> halt()
    end
  end

  # Never forward Content-Length / Content-Encoding / Transfer-Encoding: Plug/Cowboy set their
  # own and duplicates make a strict reverse proxy (Traefik) reject the response with a 502.
  defp forward_safe_headers(conn, upstream_headers) do
    Enum.reduce(upstream_headers, conn, fn {k, v}, acc ->
      k = String.downcase(k)
      if k in @forwardable, do: put_resp_header(acc, k, v), else: acc
    end)
  end

  defp build_headers(conn, extra, ip_address) do
    [
      {"X-Forwarded-For", ip_address},
      {"User-Agent", conn |> get_req_header("user-agent") |> List.first()}
      | extra
    ]
  end

  defp determine_ip_address(conn, config) do
    (config[:remote_ip_headers] || @default_remote_ip_headers)
    |> Enum.find_value(fn h -> conn |> get_req_header(h) |> List.first() end) ||
      List.to_string(:inet.ntoa(conn.remote_ip))
  end
end
