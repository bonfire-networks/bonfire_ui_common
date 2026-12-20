defmodule Bonfire.UI.Common.StaticGeneratorTest do
  @moduledoc "Generating a static page renders it through the endpoint, and an answer other than 200 is an error result, never a raise."
  use Bonfire.UI.Common.ConnCase, async: false
  @moduletag :ui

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
