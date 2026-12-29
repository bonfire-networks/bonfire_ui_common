defmodule Bonfire.UI.Common.StaticGenerator do
  @moduledoc """
  Static-site generator which can take a list of URLs served by the current Phoenix server and output static HTML for them
  """

  # TODO: refactor to use a library like https://github.com/thanos/phoenix_prerender ?

  use Untangle
  use Bonfire.Common.Config
  alias Bonfire.Common.Cache

  # @endpoint Config.get(:endpoint_module, Bonfire.Web.Endpoint)

  use Oban.Worker,
    queue: :static_generator,
    max_attempts: 1

  @impl Oban.Worker
  def perform(_job) do
    batch()
    :ok
  end

  @default_paths ["/", "/about", "/conduct", "/privacy", "/impressum"]

  @doc "Generates every configured path (see `paths/0`)."
  def batch do
    generate(paths())
  end

  @doc """
  The paths that the batch generates, and the only ones that a request under `/public/` can generate on demand, configured as `config :bonfire_ui_common, Bonfire.UI.Common.StaticGenerator, paths: [...]`. Each is an exact path with no trailing slash: a listed `/about` doesn't allow `/about/<section>`.

  A request under `/public/` for any other path answers 404 without rendering anything, so that bots probing random paths cost no page render. To serve other pages from disk, use the cache that `Bonfire.UI.Common.MaybeStaticGeneratorPlug` writes on routes marked `purgeable: true`.
  """
  def paths, do: Config.get([__MODULE__, :paths], @default_paths)

  @doc "Whether `paths/0` lists the path."
  def generatable?(path), do: path in paths()

  def base_path, do: "public"

  defp static_dir() do
    Path.join(["priv", "static", base_path()]) <> "/"
  end

  def maybe_generate(urls, opts \\ [])

  def maybe_generate(urls, opts) when is_list(urls) do
    # TODO: ttl
    dest = dest_path(opts)
    opts = opts ++ [dest: dest]

    urls
    |> Enum.reject(fn url ->
      full_path = Path.join([dest, url, "index.#{opts[:ext] || "html"}"])
      file_exists_not_expired(full_path)
    end)
    |> info("expired or doesn't exist")
    |> generate(opts)
  end

  def maybe_generate(url, opts) do
    maybe_generate([url], opts)
  end

  @decorate time()
  def generate(urls, opts \\ [])

  def generate(urls, opts) when is_list(urls) do
    dest = opts[:dest] || dest_path(opts)

    maybe_clean_and_copy_assets(dest, opts)

    urls
    |> Enum.map(fn url ->
      since = System.monotonic_time()

      with {:ok, html} <- generate_html(url) do
        write_unless_purged(url, html, dest, since)
      end
    end)
    |> debug("generated and written")
    |> Enum.frequencies_by(fn
      {:ok, _path} ->
        :ok

      other ->
        error(other, "Could not generate")
        :error
    end)
    |> info("ret")
  end

  def generate(url, opts) do
    generate([url], opts)
  end

  defp generate_html(url) do
    case get(url, %{"cache" => "skip"}) do
      %Plug.Conn{status: 200, resp_body: body} ->
        {:ok, IO.iodata_to_binary(body)}

      %Plug.Conn{status: status} ->
        {:error, {:status, status}}
    end
  end

  @doc "Dispatches a GET request in-process through the endpoint, without a network round trip, and returns the resulting conn."
  def get(url, params) do
    endpoint = Bonfire.Common.Config.endpoint_module()

    Plug.Test.conn(:get, url, params)
    |> endpoint.call(endpoint.init([]))
  end

  defp write_file(path, content, dest) do
    full_path = Path.join([dest, path, "index.html"])
    info(full_path, "write_file full_path (dest=#{dest}, path=#{path})")
    dirname = Path.dirname(full_path)

    with :ok <- File.mkdir_p(dirname),
         :ok <- write_atomically(full_path, content) do
      write_compressed(full_path, content)
      info(full_path, "write_file success")
      {:ok, path}
    else
      e ->
        info(e, "write_file failed for #{full_path}")
        {:error, path}
    end
  end

  defp write_compressed(full_path, content) do
    # Write gzip companion so Plug.Static can serve it (avoids strong-ETag
    # blocking Bandit's built-in compression for static-cached pages).
    gz = :zlib.gzip(content)
    write_atomically(full_path <> ".gz", gz)

    # Write brotli companion if available (better ratio than gzip).
    if Code.ensure_loaded?(:brotli) do
      case :brotli.encode(content) do
        {:ok, br} -> write_atomically(full_path <> ".br", br)
        _ -> :ok
      end
    end
  end

  # a page being served can be rewritten at any time: writing in place would cut it short for whoever is reading it, while a rename leaves them the version they started
  defp write_atomically(path, content) do
    temp = "#{path}.tmp-#{System.unique_integer([:positive])}"

    with :ok <- File.write(temp, content),
         :ok <- File.rename(temp, path) do
      :ok
    else
      e ->
        File.rm(temp)
        error(e, "Could not write #{path}")
    end
  end

  # the purge marks the page before deleting it, so checking again after writing also catches one that ran during the write
  defp write_unless_purged(url, content, dest, since) do
    if purged_since?(url, since) do
      info(url, "not written, as it was purged since it was rendered")
      {:error, {:purged, url}}
    else
      with {:ok, _} = written <- write_file(url, content, dest) do
        if purged_since?(url, since) do
          delete_page(Path.join([dest, url, "index.html"]))
          {:error, {:purged, url}}
        else
          written
        end
      end
    end
  end

  @doc "Deletes a page's file and its compressed versions, returning the result for the page itself."
  def delete_page(full_path) do
    File.rm(full_path <> ".gz")
    File.rm(full_path <> ".br")
    File.rm(full_path)
  end

  # only has to outlast the rendering and writing of a page
  @purge_marker_ttl to_timeout(minute: 10)

  @doc """
  Records that pages are being purged, by `:url` or by `:tag` (which covers every path under it), so that a page rendered before now isn't written after the purge. Call it before deleting the files.

  The record is kept in the memory of this node, as the files are on its disk.
  """
  def mark_purged(kind, paths) when kind in [:url, :tag] and is_list(paths) do
    # Cachex may not be running (eg. in a mix task), and then no page is being served either
    if Process.whereis(:bonfire_cache) do
      now = System.monotonic_time()

      Enum.each(
        paths,
        &Cache.put(purge_marker_key(kind, &1), now, expire: @purge_marker_ttl, async: false)
      )
    end

    :ok
  end

  @doc "Whether the page at this path, or a tag it is under, was purged at or after the given `System.monotonic_time/0`."
  def purged_since?(url, since) do
    segments = String.split(url, "/", trim: true)

    # the path itself and all its ancestors, up to the root
    tags = for n <- 0..length(segments), do: segments |> Enum.take(n) |> Enum.join("/")

    [purge_marker_key(:url, url) | Enum.map(tags, &purge_marker_key(:tag, &1))]
    |> Cache.get_many()
    |> Enum.any?(fn {_key, purged_at} -> purged_at >= since end)
  end

  defp purge_marker_key(kind, path), do: "static_gen_purged:#{kind}:#{String.trim(path, "/")}"

  defp maybe_clean_and_copy_assets(dest, opts) do
    if opts[:first_delete_output_dir], do: clean_files(dest)
    if opts[:copy_static_assets], do: copy_assets(static_dir(), dest)
  end

  defp clean_files(dest) do
    with {:ok, _} <- File.rm_rf(dest) do
      :ok
    else
      error -> error(error)
    end
  end

  defp copy_assets(src, dest) do
    pars = ["-r", src, dest]

    with {_out, 0} <- System.cmd("rsync", pars) do
      :ok
    else
      error -> error(error)
    end
  end

  @doc """
  Base directory where static files are written.

  Reads `output_dir` from opts, then config, then falls back to
  `priv/static/public/` under the OTP app's priv dir. If the resolved value
  is an absolute path it is used as-is; relative paths are resolved via
  `Application.app_dir`.

  In tests, set a process-local temp dir:

      Process.put([:bonfire_ui_common, Bonfire.UI.Common.StaticGenerator, :output_dir], "/tmp/my_dir")
  """
  def dest_path(opts \\ []) do
    dir = opts[:output_dir] || Config.get([__MODULE__, :output_dir]) || static_dir()

    if Path.type(dir) == :absolute do
      dir
    else
      Application.app_dir(Config.get(:umbrella_otp_app) || Config.get!(:otp_app), dir)
    end
    |> info("path")
  end

  @doc "Write a response body directly to the static cache at the given URL path. With `since:` (the `System.monotonic_time/0` from before the page was rendered), it isn't written if it was purged since then, as it may show what the purge was for."
  def cache_response(url, body, opts \\ []) do
    case opts[:since] do
      nil -> write_file(url, body, dest_path(opts))
      since -> write_unless_purged(url, body, dest_path(opts), since)
    end
  end

  def file_exists_not_expired(file) do
    case file_exists_age(file) |> info("age") do
      false -> false
      # seconds
      age -> age < 60
    end
  end

  def file_exists_age(file) when is_binary(file) do
    with {:ok, %{ctime: ts}} <- File.stat(file, time: :posix) do
      System.os_time(:second) - ts
      # date
      # |> DateTime.from_unix!()
      # |> debug
      # |> DateTime.diff(..., DateTime.utc_now(), :second)
      # |> debug
    else
      _ ->
        false
    end
  end
end
