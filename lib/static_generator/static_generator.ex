defmodule Bonfire.UI.Common.StaticGenerator do
  @moduledoc """
  Static-site generator which can take a list of URLs served by the current Phoenix server and output static HTML for them
  """

  # TODO: refactor to use a library like https://github.com/thanos/phoenix_prerender ?

  use Untangle
  use Bonfire.Common.Config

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
      with {:ok, html} <- generate_html(url) do
        write_file(url, html, dest)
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
         :ok <- File.write(full_path, content) do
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
    File.write(full_path <> ".gz", gz)

    # Write brotli companion if available (better ratio than gzip).
    if Code.ensure_loaded?(:brotli) do
      case :brotli.encode(content) do
        {:ok, br} -> File.write(full_path <> ".br", br)
        _ -> :ok
      end
    end
  end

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

  @doc "Write a response body directly to the static cache at the given URL path."
  def cache_response(url, body, opts \\ []) do
    write_file(url, body, dest_path(opts))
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
