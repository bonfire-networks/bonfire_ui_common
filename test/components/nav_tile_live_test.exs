defmodule Bonfire.UI.Common.NavTileLiveTest do
  use ExUnit.Case, async: false

  # bucket this into the ui CI leg: bare `ExUnit.Case` skips the tag the extension case templates apply
  @moduletag :ui

  import ExUnit.CaptureLog

  doctest Bonfire.UI.Common.NavTileLive

  defmodule ExplicitHrefExtension do
    use Bonfire.Common.Utils

    declare_extension("Explicit href", href: "/an_explicit_href")
  end

  describe "an extension's declared href" do
    test "a module with a route links to it" do
      assert Bonfire.UI.Messages.MessagesLive.declared_extension()[:href] == "/messages"
    end

    test "an explicit href is kept" do
      assert ExplicitHrefExtension.declared_extension()[:href] == "/an_explicit_href"
    end

    test "a module with no route has no href, and no warning is logged" do
      {declared, log} =
        with_log(fn -> Bonfire.UI.Common.declared_extension() end)

      assert declared[:name]
      assert declared[:href] == nil
      refute log =~ "Router didn't return a valid path"
    end
  end
end
