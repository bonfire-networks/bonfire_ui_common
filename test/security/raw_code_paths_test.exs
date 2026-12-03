defmodule Bonfire.UI.Common.RawCodePathsTest do
  @moduledoc """
  `/extensions/code/raw/*path` shows instance admins the source of the instance's extensions, and `/extensions/docs/*path` the generated docs. Each must serve only files of its own kind from its own folders, never other files the app can read, such as config or anything outside the app directory.
  """
  use Bonfire.UI.Common.ConnCase, async: false
  @moduletag :ui

  # where the controller's source is, relative to the app: `extensions/…` in a dev checkout, `deps/…` in CI
  defp source_file do
    Bonfire.UI.Common.RawCodeController.__info__(:compile)[:source]
    |> to_string()
    |> Path.relative_to(File.cwd!())
  end

  setup do
    account = fake_account!()
    admin = fake_admin!(account)

    {:ok, admin_conn: conn(user: admin, account: account)}
  end

  # the positive first: an admin gets an extension's source, so the refusals below mean something
  test "an admin can read an extension's source, as text", %{admin_conn: admin_conn} do
    served = get(admin_conn, "/extensions/code/raw/" <> source_file())

    assert served.status == 200
    assert served.resp_body =~ "defmodule Bonfire.UI.Common.RawCodeController"
    # MIME doesn't know `.ex`, which would make browsers download the file rather than show it
    assert ["text/plain" <> _] = Plug.Conn.get_resp_header(served, "content-type")
  end

  test "a guest can't read an extension's source" do
    served = get(conn(), "/extensions/code/raw/" <> source_file())

    refute served.status == 200
    refute served.resp_body =~ "defmodule Bonfire.UI.Common.RawCodeController"
  end

  test "an admin can't read the app's config through it", %{admin_conn: admin_conn} do
    served = get(admin_conn, "/extensions/code/raw/config/runtime.exs")

    refute served.status == 200
    refute served.resp_body =~ "import Config"
  end

  test "an admin can't climb out of the source folders with `..`", %{admin_conn: admin_conn} do
    served = get(admin_conn, "/extensions/code/raw/extensions/../config/runtime.exs")

    refute served.status == 200
    refute served.resp_body =~ "import Config"
  end

  test "a guest can't climb out of the docs folder with `..`" do
    served = get(conn(), "/extensions/docs/../../config/runtime.exs")

    refute served.status == 200
    refute served.resp_body =~ "import Config"
  end
end
