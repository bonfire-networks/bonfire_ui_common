defmodule Bonfire.UI.Common.ViewCodeLiveTest do
  use Bonfire.UI.Common.ConnCase, async: true

  @moduletag :ui

  import ExUnit.CaptureLog
  require Logger

  setup do
    account = fake_account!()
    me = fake_user!(account)

    {:ok, conn: conn(user: me, account: account)}
  end

  test "source lines are numbered as #L links, and the selected function's line is highlighted",
       %{
         conn: conn
       } do
    conn
    |> visit("/settings/extensions/code/Bonfire.Common.Text/code_syntax")
    |> wait_async()
    |> assert_has("span#L1.l-line a.l-line-number[href='#L1']", text: "1")
    # matched on one token, since PhoenixTest drops the whitespace-only text node between `def` and the function name
    |> assert_has(".l-line.l-highlighted .l-function", text: "code_syntax")
    |> refute_has("#left_gutter")
  end

  test "an app or module that doesn't exist shows no code, without trying to load the code of a nil module",
       %{conn: conn} do
    # CI runs at `notice`: the capture below needs `error` events, which are emitted at that level
    log =
      capture_log([level: :error], fn ->
        conn
        |> visit("/settings/extensions/code/Bonfire.Nothing.Like.This")
        |> wait_async()
        |> refute_has("section.code")

        Logger.error("view_code_live_test capture marker")
      end)

    # the positive first: the capture sees events, and the page does report the module can't be loaded
    assert log =~ "view_code_live_test capture marker"
    assert log =~ "Cannot load code of app or module"

    refute log =~ "Could not get source"
  end
end
