defmodule Bonfire.UI.Common.StaticGeneratorTest do
  @moduledoc "Generating a static page renders it through the endpoint, and an answer other than 200 is an error result, never a raise."
  use Bonfire.UI.Common.ConnCase, async: false
  @moduletag :ui

  alias Bonfire.UI.Common.Cache.HTTPPurge.StaticGenerator, as: PurgeAdapter
  alias Bonfire.UI.Common.MaybeStaticGeneratorPlug
  alias Bonfire.UI.Common.StaticGenerator

  setup do
    dir =
      Path.join(System.tmp_dir!(), "static_generator_test_#{System.unique_integer([:positive])}")

    on_exit(fn -> File.rm_rf!(dir) end)
    {:ok, dir: dir}
  end

  test "a page that answers 200 is written", %{dir: dir} do
    assert %{ok: 1} = StaticGenerator.generate("/about", output_dir: dir, dest: dir)
    assert File.exists?(Path.join([dir, "about", "index.html"]))
  end

  test "a page that answers 404 is counted as an error and not written", %{dir: dir} do
    path = "/no_such_page_#{System.unique_integer([:positive])}"
    assert %{error: 1} = StaticGenerator.generate(path, output_dir: dir, dest: dir)
    refute File.exists?(Path.join([dir, String.trim_leading(path, "/"), "index.html"]))
  end

  # a guest page is written after it was rendered: if it was purged in between, it was rendered from what the purge was for, so writing it would bring the outdated page back
  describe "a page purged while it was being rendered" do
    setup %{dir: dir} do
      Process.put([:bonfire_ui_common, StaticGenerator, :output_dir], dir)
      Process.put([:bonfire_common, Bonfire.Common.Cache.HTTPPurge, :adapters], [PurgeAdapter])

      Process.put([:bonfire_ui_common, MaybeStaticGeneratorPlug, :sync_static_write], true)

      path = "/purge_race_#{System.unique_integer([:positive])}/page"
      {:ok, path: path, page_file: Path.join([dir, path, "index.html"])}
    end

    # a guest's request goes through the plug, `during_render` runs, and then the page is sent
    defp request_page(path, during_render) do
      conn =
        Plug.Test.conn(:get, path)
        |> Plug.Test.init_test_session(%{})
        |> MaybeStaticGeneratorPlug.call(MaybeStaticGeneratorPlug.init([]))

      refute conn.halted
      during_render.()
      Plug.Conn.send_resp(conn, 200, "rendered page")
    end

    test "control: a page that wasn't purged is written", %{path: path, page_file: file} do
      request_page(path, fn -> :ok end)
      assert File.read!(file) == "rendered page"
    end

    test "it isn't written when its URL was purged", %{path: path, page_file: file} do
      request_page(path, fn -> PurgeAdapter.bust_urls([path]) end)
      refute File.exists?(file)
      refute File.exists?(file <> ".gz")
    end

    test "it isn't written when a tag it is under was purged", %{path: path, page_file: file} do
      request_page(path, fn -> PurgeAdapter.bust_tags([Path.dirname(path)]) end)
      refute File.exists?(file)
    end

    test "it is written when only another page was purged", %{path: path, page_file: file} do
      request_page(path, fn -> PurgeAdapter.bust_urls([path <> "_other"]) end)
      assert File.exists?(file)
    end

    test "the next request after the purge writes it", %{path: path, page_file: file} do
      request_page(path, fn -> PurgeAdapter.bust_urls([path]) end)
      request_page(path, fn -> :ok end)
      assert File.exists?(file)
    end
  end

  test "someone in the middle of reading a page when it is rewritten gets all of the version they started",
       %{dir: dir} do
    page = Path.join([dir, "rewritten", "index.html"])
    StaticGenerator.cache_response("/rewritten", "first half, second half", output_dir: dir)

    {:ok, reader} = :file.open(page, [:read, :raw, :binary])
    assert {:ok, "first half"} = :file.read(reader, 10)

    StaticGenerator.cache_response("/rewritten", "new", output_dir: dir)

    assert {:ok, ", second half"} = :file.read(reader, 100)
    :file.close(reader)

    assert File.read!(page) == "new"
    # nothing is left next to the page and its compressed versions
    assert File.ls!(Path.dirname(page)) -- ["index.html", "index.html.gz", "index.html.br"] == []
  end

  describe "the configured paths" do
    setup %{dir: dir} do
      Process.put([:bonfire_ui_common, StaticGenerator, :output_dir], dir)
      Process.put([:bonfire_ui_common, StaticGenerator, :paths], ["/about"])
      {:ok, conn: conn()}
    end

    test "a request under /public for a configured path generates it and redirects there", %{
      conn: conn,
      dir: dir
    } do
      conn = get(conn, "/#{StaticGenerator.base_path()}/about")
      assert redirected_to(conn) == "/#{StaticGenerator.base_path()}/about"
      assert File.exists?(Path.join([dir, "about", "index.html"]))
    end

    test "a request under /public for a page that exists but isn't configured answers 404 without generating it",
         %{conn: conn, dir: dir} do
      conn = get(conn, "/#{StaticGenerator.base_path()}/conduct")
      assert conn.status == 404
      refute File.exists?(Path.join([dir, "conduct", "index.html"]))
    end

    test "a request under /public for a bot probe answers 404", %{conn: conn} do
      conn = get(conn, "/#{StaticGenerator.base_path()}/css.php")
      assert conn.status == 404
    end

    test "the batch generates the configured paths only", %{dir: dir} do
      assert %{ok: 1} = StaticGenerator.batch()
      assert File.exists?(Path.join([dir, "about", "index.html"]))
      refute File.exists?(Path.join([dir, "conduct", "index.html"]))
    end
  end
end
