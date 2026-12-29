defmodule Bonfire.UI.Common.MaybeStaticGeneratorPlug do
  @moduledoc """
  Plug that serves cacheable public pages from a oneor two tier cache for unauthenticated guests, before the request reaches Phoenix routing:

  1. **Memory cache** (Cachex) — fastest path. Only active when `memory_cache_threshold` is configured (default: disabled). Pages are promoted from disk to memory after reaching the threshold hit count.
  2. **Disk cache** (`Plug.Static`) — serves pre-generated HTML files from `priv/static/public/<path>/index.html`. Always active for unauthenticated requests.

  If both tiers miss (or are bypassed for authenticated users / non-empty query strings), the plug passes through to the normal Phoenix/LiveView pipeline unchanged.

  Static files must be pre-generated via `Bonfire.UI.Common.StaticGenerator.generate/2` (or the Oban batch job) for the disk tier to serve anything. Optionally, when `purgeable: true` is set on the pipeline/route definition, a `before_send` hook also writes fresh unauthenticated responses to disk automatically, keeping the cache warm on cache misses.

  ## Configuration

      config :bonfire_ui_common, Bonfire.UI.Common.MaybeStaticGeneratorPlug,
        # Number of disk-cache hits before a page is promoted to the in-memory cache.
        # Set to nil or 0 (default) to disable the memory cache tier entirely.
        memory_cache_threshold: 10,
        # How long a page stays in the memory cache after promotion (default: 5 minutes).
        memory_cache_ttl: :timer.minutes(5),
        # How long the per-URL hit counter lives (default: 1 hour).
        memory_hits_ttl: :timer.hours(1)
  """

  use Plug.Builder
  import Plug.Conn
  import Untangle

  use Bonfire.Common.Config
  alias Bonfire.Common.Cache
  alias Bonfire.UI.Common.StaticGenerator

  plug(:maybe_forget_guest_timezone)
  plug(:maybe_make_request_path_static)
  plug(:maybe_serve_static)
  plug(:maybe_register_cache_writer)

  # Plug.Static.call/2 requires initialized opts (a struct/map with :at, :only_rules, etc).
  # Passing a raw keyword list falls through to the no-op clause and never serves files.
  @static_opts Plug.Static.init(
                 at: "/",
                 from: {:bonfire, "priv/static/#{Bonfire.UI.Common.StaticGenerator.base_path()}"},
                 gzip: true,
                 brotli: true
               )

  @memory_cache_prefix "static_gen:"
  @hits_cache_prefix "static_gen_hits:"

  @doc "Drops a guest's time zone (`Bonfire.UI.Common.Plugs.ClientTimezonePlug`), as the page may be saved here or by a CDN, and served to guests in other zones."
  def maybe_forget_guest_timezone(conn, _opts) do
    if Bonfire.UI.Common.session_logged_in?(conn),
      do: conn,
      else: %{conn | assigns: Map.delete(conn.assigns, :client_timezone)}
  end

  # Only for requests `maybe_make_request_path_static/2` marked as guest ones: the memory tier is keyed by path alone, so it would otherwise hand the guest page to someone signed in.
  def maybe_serve_static(conn, _opts) do
    if conn.private[:static_cacheable] == true do
      with_static_cache(conn, &do_maybe_serve_static/1)
    else
      conn
    end
  end

  # In the test env the shared static cache is bypassed by default, so ordinary tests always exercise the controller/LiveView instead of being served a stale pre-generated `index.html` left on disk (e.g. from a dev run or the static-generator). Cache-specific tests opt back in by setting `sync_static_write` (they all do), so their serve-from-cache assertions still run.
  # Compile-time env branch: outside test this only calls `fun` (no config read per request). It wraps the cache step instead of returning a boolean, because an `if` on a constant `true` makes the type checker warn at each call site.
  if Config.env() == :test do
    defp with_static_cache(conn, fun) do
      if Config.get([__MODULE__, :sync_static_write], false), do: fun.(conn), else: conn
    end
  else
    defp with_static_cache(conn, fun), do: fun.(conn)
  end

  defp do_maybe_serve_static(conn) do
    request_path = conn.request_path || "/"
    #  workaround for URLs like /@user@localhost:4000
    if not String.contains?(request_path, ":") do
      url = conn.private[:original_request_path] || conn.request_path

      case memory_cache_get(url) do
        {content_type, body}
        when is_binary(content_type) and (is_binary(body) or is_list(body)) ->
          info(url, "serving from memory cache")

          conn
          |> put_resp_content_type(content_type)
          |> send_resp(200, body)
          |> halt()

        nil ->
          serve_static_from_disk(conn, url)

        other ->
          # Guard against a malformed/legacy cache entry (e.g. a non-iodata body),
          # which would otherwise crash deep in Plug.Conn.resp/3. Drop it and
          # regenerate from disk instead.
          error(other, "static_gen: unexpected cache entry shape for #{url}, ignoring cache")
          serve_static_from_disk(conn, url)
      end
    else
      conn
    end
  end

  defp serve_static_from_disk(conn, url) do
    result = Plug.Static.call(conn, @static_opts)
    if result.halted, do: maybe_track_and_promote(url, result)
    result
  end

  defp memory_cache_get(url) do
    threshold = memory_cache_threshold()

    if not is_nil(threshold) and threshold != 0 do
      Cache.get!(@memory_cache_prefix <> url)
    end
  end

  defp maybe_track_and_promote(url, conn) do
    with threshold when not is_nil(threshold) and threshold != 0 <- memory_cache_threshold() do
      hits_key = @hits_cache_prefix <> url
      # Sync writes: otherwise concurrent requests past the threshold can all fire
      # promotion tasks in parallel and still miss cache on the next request until
      # the async ETS write lands. Cachex put is essentially free.
      new_hits = (Cache.get!(hits_key) || 0) + 1
      Cache.put(hits_key, new_hits, expire: memory_hits_ttl(), async: false)

      if new_hits >= threshold do
        path =
          Path.join([
            StaticGenerator.dest_path(),
            String.trim_leading(url, "/"),
            "index.html"
          ])

        content_type =
          conn |> get_resp_header("content-type") |> List.first() || "text/html"

        with {:ok, body} <- File.read(path) do
          info(url, "promoting to memory cache after #{new_hits} disk hits")

          Cache.put(@memory_cache_prefix <> url, {content_type, body},
            expire: memory_cache_ttl(),
            async: false
          )
        end
      end
    end
  end

  defp memory_cache_threshold do
    Bonfire.Common.Config.get(
      [__MODULE__, :memory_cache_threshold],
      nil
    )
  end

  defp memory_cache_ttl do
    Bonfire.Common.Config.get(
      [__MODULE__, :memory_cache_ttl],
      :timer.minutes(5)
    )
  end

  defp memory_hits_ttl do
    Bonfire.Common.Config.get(
      [__MODULE__, :memory_hits_ttl],
      :timer.hours(1)
    )
  end

  @doc "Registers a before_send hook to write the response body to the static cache when the StaticGenerator purge adapter is active (configured via HTTPPurge adapters, or Process.put in tests), but only for unauthenticated responses that carry a surrogate-key header (set by CacheControlPlug, purgeable: true)."
  def maybe_register_cache_writer(conn, _opts) do
    if static_generator_adapter?() do
      conn
      # from before the page loads its data, so that a purge during the render is noticed when writing it
      |> put_private(:static_cache_since, System.monotonic_time())
      |> register_before_send(&maybe_write_static_cache/1)
    else
      conn
    end
  end

  defp maybe_write_static_cache(conn) do
    cond do
      # only the page itself: an error, a redirect or an empty answer would be served as the page
      conn.status != 200 ->
        :ok

      cacheable_response?(conn) ->
        # Use the original request path saved before maybe_make_request_path_static
        # rewrote it to include /index.html — otherwise we'd write to the wrong path.
        url = conn.private[:original_request_path] || conn.request_path
        do_write_cache(conn, url)

      # Embed routes opted in via cache_query_string: true on CacheControlPlug.
      # The CacheControlPlug runs after MaybeStaticGeneratorPlug, so the flag is
      # only visible here (before_send fires after the full pipeline).
      conn.private[:cache_query_string] == true and conn.query_string != "" and
        not authenticated?(conn) and not has_flash?(conn) ->
        url =
          conn.private[:qs_hashed_path] || qs_hashed_path(conn.request_path, conn.query_string)

        do_write_cache(conn, url)

      true ->
        :ok
    end

    conn
  end

  # TODO: the cache holds one language per path, so every guest gets the language of whichever guest wrote the file first. Write one file per language (cache key and `bust_urls` purge include the language), and send `Vary: Accept-Language` so a CDN keeps them apart too.
  defp do_write_cache(conn, url) do
    tags = conn |> get_resp_header("surrogate-key") |> Enum.flat_map(&String.split/1)
    body = conn.resp_body
    opts = [tags: tags, since: conn.private[:static_cache_since]]
    # Write to disk asynchronously so the response is not delayed by the file write.
    # In tests, use Process.put([:bonfire_ui_common, :sync_static_write], true)
    # to write synchronously so assertions can check the file immediately.
    if Config.get([__MODULE__, :sync_static_write], false) do
      Bonfire.UI.Common.StaticGenerator.cache_response(url, body, opts)
    else
      Task.start(fn ->
        Bonfire.UI.Common.StaticGenerator.cache_response(url, body, opts)
      end)
    end
  end

  defp qs_hashed_path(path, ""), do: path

  defp qs_hashed_path(path, qs) do
    hash = :crypto.hash(:sha256, qs) |> Base.encode16(case: :lower) |> binary_part(0, 8)
    path <> "/_qs_" <> hash
  end

  # A response is written to the static cache when:
  #   1. The route went through MaybeStaticGeneratorPlug for an unauthenticated
  #      request — the plug sets :static_cacheable in conn.private as the opt-in signal.
  #   2. The controller did not authenticate the user (assigns check fires after the
  #      LiveView/controller runs and may have set current_user).
  #   3. No session-specific flash messages are present in the rendered HTML.
  defp cacheable_response?(conn) do
    conn.private[:static_cacheable] == true and
      not authenticated?(conn) and
      not has_flash?(conn) and
      not Bonfire.UI.Common.Plugs.LiveViewFormat.email_mode?(conn)
  end

  # Use value-based checks rather than Map.has_key? so that assigns like
  # current_user: nil (set by some LiveView on_mount hooks even for guests)
  # do not incorrectly block caching of unauthenticated responses.
  defp authenticated?(conn) do
    not is_nil(conn.assigns[:current_user]) or not is_nil(conn.assigns[:current_account])
  end

  # Don't cache responses that contain flash messages — flash is session-specific
  # and must not be served to other users from the shared static cache.
  defp has_flash?(conn) do
    flash = conn.assigns[:flash] || %{}
    flash != %{}
  end

  defp static_generator_adapter? do
    Bonfire.UI.Common.Cache.HTTPPurge.StaticGenerator in Bonfire.Common.Cache.HTTPPurge.adapters()
  end

  # do not serve cache when logged in
  def maybe_make_request_path_static(%{assigns: %{current_account: %{}}} = conn, _),
    do: conn

  def maybe_make_request_path_static(%{assigns: %{current_user: %{}}} = conn, _), do: conn

  # For embed routes with cache_query_string: true, serve a per-query-string
  # cache entry keyed by a short hash if it already exists on disk.
  # Falls through to the controller (and before_send writes the cache) on miss.
  def maybe_make_request_path_static(
        %{query_string: qs, request_path: path} = conn,
        _
      )
      when qs != "" do
    if not Bonfire.UI.Common.session_logged_in?(conn) do
      hashed = qs_hashed_path(path, qs)

      full =
        Path.join([StaticGenerator.dest_path(), String.trim_leading(hashed, "/"), "index.html"])

      if File.exists?(full) do
        conn
        |> put_private(:qs_hashed_path, hashed)
        |> serve_from_static(hashed)
      else
        conn
      end
    else
      conn
    end
  end

  # For any other unauthenticated request, try to serve from static disk cache.
  # Uses session (not assigns) because current_user may not be loaded yet in the
  # :cacheable pipeline. Falls through to the controller if no file exists.
  # An account signed in without a chosen profile counts as signed in, like `GuestOnly` does:
  # otherwise it gets the guest page, and its "Sign in" link bounces straight back to it.
  def maybe_make_request_path_static(conn, _) do
    if not Bonfire.UI.Common.session_logged_in?(conn) do
      serve_from_static(conn, conn.request_path)
    else
      info("do not use cache when signed in")
      conn
    end
  end

  # Marks conn as eligible for static caching and rewrites request_path and
  # path_info so Plug.Static (which uses path_info) finds the pre-generated file.
  defp serve_from_static(conn, path) do
    with_static_cache(conn, &do_serve_from_static(&1, path))
  end

  defp do_serve_from_static(conn, path) do
    path_info = path |> String.trim_leading("/") |> String.split("/", trim: true)

    conn
    |> put_private(:original_request_path, path)
    |> put_private(:static_cacheable, true)
    |> Map.merge(%{request_path: path, path_info: path_info})
    |> Bonfire.UI.Common.StaticGeneratedPlug.make_request_path_static()
  end
end
