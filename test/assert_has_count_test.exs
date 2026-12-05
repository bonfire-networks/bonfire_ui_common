defmodule Bonfire.UI.Common.AssertHasCountTest do
  use ExUnit.Case, async: true

  # bucket this into the ui CI leg: bare `ExUnit.Case` skips the tag the extension case templates apply
  @moduletag :ui

  import ExUnit.CaptureIO
  alias Bonfire.UI.Common.Testing.Helpers

  defp session(html) do
    Phoenix.ConnTest.build_conn(:get, "/")
    |> Plug.Conn.put_resp_content_type("text/html")
    |> Plug.Conn.send_resp(200, "<html><body>#{html}</body></html>")
    |> PhoenixTest.Static.build()
  end

  setup do
    {:ok, session: session("<article></article><article></article><article></article>")}
  end

  test "passes when the number found matches :count", %{session: session} do
    assert %PhoenixTest.Static{} = Helpers.assert_has_count(session, "article", count: 3)
  end

  test "passes when the number found is within :greater_than", %{session: session} do
    assert %PhoenixTest.Static{} = Helpers.assert_has_count(session, "article", greater_than: 2)
  end

  test "fails when the number found is not within :greater_than", %{session: session} do
    assert_raise ExUnit.AssertionError, fn ->
      Helpers.assert_has_count(session, "article", greater_than: 3)
    end
  end

  test "fails when the number found is not the :count", %{session: session} do
    assert_raise ExUnit.AssertionError, fn ->
      Helpers.assert_has_count(session, "article", count: 2)
    end
  end

  test "does not print debug output of the number found", %{session: session} do
    out = capture_io(fn -> Helpers.assert_has_count(session, "article", greater_than: 2) end)
    refute out =~ "found"
  end

  test "refuses to pass without any count option, whatever number is found", %{session: session} do
    assert_raise ArgumentError, ~r/:count/, fn ->
      Helpers.assert_has_count(session, "article")
    end
  end
end
