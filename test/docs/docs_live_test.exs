defmodule Bonfire.UI.Common.DocsLiveTest do
  use Bonfire.UI.Common.ConnCase, async: true

  @fixtures Path.expand("../fixtures/docs", __DIR__)

  # the docs folder is `docs/exdoc` as built by `just docs`, which tests do not run
  setup do
    Process.put([:bonfire_common, Bonfire.Common.Docs, :dir], @fixtures)
    :ok
  end

  test "a guest reads a guide, with its live example between the paragraphs" do
    conn()
    |> visit("/docs/counter-guide")
    |> assert_has("h1", text: "Counting")
    |> assert_has("p", text: "Before the example.")
    |> assert_has("[data-role=live_example] [data-role=count]", text: "0")
    |> assert_has("p", text: "After the example.")
    |> refute_has("a[href^='example:']")
  end

  test "clicking the live example in a guide changes it" do
    conn()
    |> visit("/docs/counter-guide")
    |> click_button("[data-role=live_example] button", "Add one")
    |> assert_has("[data-role=live_example] [data-role=count]", text: "1")
  end

  test "an example link naming no known examples module is dropped, and the text around it stays" do
    conn()
    |> visit("/docs/unknown-example")
    |> assert_has("p", text: "Before the link.")
    |> assert_has("p", text: "After the link.")
    |> refute_has("[data-role=live_example]")
  end

  test "an unknown page is not found" do
    assert redirected_to(get(build_conn(), "/docs/no-such-page")) == "/error/not_found"
  end

  # `../docs/counter-guide` leads back to the fixture page, so only the name check stops it
  test "a page name cannot reach outside the docs folder" do
    assert redirected_to(get(build_conn(), "/docs/..%2Fdocs%2Fcounter-guide")) ==
             "/error/not_found"
  end
end
