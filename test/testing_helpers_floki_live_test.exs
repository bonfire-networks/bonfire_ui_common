defmodule Bonfire.UI.Common.Testing.HelpersFlokiLiveTest do
  @moduledoc """
  `floki_live/2` mounts a LiveView from a path and returns the view and its parsed HTML.
  """
  use Bonfire.UI.Common.ConnCase, async: true
  @moduletag :ui

  alias Bonfire.UI.Common.Testing.Helpers

  test "floki_live mounts a LiveView by path" do
    assert {_view, doc} = Helpers.floki_live(Phoenix.ConnTest.build_conn(), "/about")
    assert Floki.text(doc) != ""
  end
end
