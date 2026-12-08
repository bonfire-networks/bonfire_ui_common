defmodule Bonfire.UI.Common.PhoenixHTMLSafeMapTest do
  @moduledoc "A template that ends up rendering a plain map (eg. a remote page's JSON-LD object where a string was expected) shows the map's label in production instead of crashing the page. In tests the fallback raises, so a test still catches the template that needs fixing. The label itself is tested with `Bonfire.Common.Text.map_label/1`."
  use ExUnit.Case, async: true

  # bucket this into the ui CI leg: bare `ExUnit.Case` skips the tag the extension case templates apply
  @moduletag :ui

  test "a map that reaches a template is reported, not left to the missing protocol impl" do
    assert_raise RuntimeError, ~r/tried to render a plain map/, fn ->
      Phoenix.HTML.Safe.to_iodata(%{
        "@context" => "https://schema.org",
        "@type" => "Organization",
        "name" => nil
      })
    end
  end
end
