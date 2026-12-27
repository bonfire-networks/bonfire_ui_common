defmodule Bonfire.UI.Common.LinkPatchLiveTest do
  use Bonfire.UI.Common.ConnCase, async: true
  @moduletag :ui

  import Phoenix.LiveViewTest
  alias Bonfire.UI.Common.LinkPatchLive

  # the call sites as a template writes them, so that Surface does what it does for a tag
  defmodule PatchTag do
    use Surface.Component
    alias Bonfire.UI.Common.LinkPatchLive

    def render(assigns) do
      ~F"""
      <LinkPatchLive to="https://example.com/thing" label="the label" />
      """
    end
  end

  defmodule LinkTag do
    use Surface.Component
    alias Bonfire.UI.Common.LinkLive

    def render(assigns) do
      ~F"""
      <LinkLive to="https://example.com/thing" label="the label" />
      """
    end
  end

  defmodule PatchTagWithContent do
    use Surface.Component
    alias Bonfire.UI.Common.LinkPatchLive

    def render(assigns) do
      ~F"""
      <LinkPatchLive
        to="https://example.com/thing"
        class="some-class"
        label="the label"
        opts={"data-role": "thing"}
      >
        <span>inner</span>
      </LinkPatchLive>
      """
    end
  end

  defmodule LinkTagWithContent do
    use Surface.Component
    alias Bonfire.UI.Common.LinkLive

    def render(assigns) do
      ~F"""
      <LinkLive
        to="https://example.com/thing"
        class="some-class"
        label="the label"
        opts={"data-role": "thing"}
      >
        <span>inner</span>
      </LinkLive>
      """
    end
  end

  defp render_link(to, opts) do
    render_component(&LinkPatchLive.render/1, Keyword.merge([to: to, label: "the label"], opts))
  end

  # a duplicated attribute would let the browser keep only the first one
  defp aria_labels(html),
    do: ~r/aria-label="([^"]*)"/ |> Regex.scan(html) |> Enum.map(&List.last/1)

  # every value of an attribute, so that a duplicated one shows
  defp attr(html, name),
    do: ~r/\s#{name}="([^"]*)"/ |> Regex.scan(html) |> Enum.map(&List.last/1)

  describe "http(s) URLs are handled by LinkLive" do
    @external "https://example.com/thing"

    test "an external one is a plain link targeting the top window" do
      html = render_link(@external, [])

      assert attr(html, "href") == [@external]
      assert attr(html, "target") == ["_top"]
      assert attr(html, "data-phx-link") == []
      assert html =~ "the label"
    end

    test "the page's link_target is followed, as for any LinkLive" do
      html = render_link(@external, __context__: %{link_target: "_blank"})

      assert attr(html, "target") == ["_blank"]
      assert attr(html, "rel") == ["noopener"]
    end

    test "a target passed in opts is the only one" do
      html = render_link(@external, opts: [target: "_blank"])

      assert attr(html, "target") == ["_blank"]
    end

    test "one on this instance is a live navigation to its local path" do
      html = render_link(Bonfire.Common.URIs.base_url() <> "/some/path", [])

      assert attr(html, "href") == ["/some/path"]
      assert attr(html, "data-phx-link") == ["redirect"]
    end

    test "one on this instance with a target in opts is left to the browser" do
      html = render_link(Bonfire.Common.URIs.base_url() <> "/some/path", opts: [target: "_blank"])

      assert attr(html, "target") == ["_blank"]
      # live navigation as well would open the page twice
      assert attr(html, "data-phx-link") == []
    end
  end

  describe "an http(s) URL renders what a `<LinkLive>` tag with the same props renders" do
    # the elements, without the debug comments that name the templates which rendered them
    defp normalise(html),
      do:
        html
        |> String.replace(~r/<!--.*?-->/s, "")
        |> LazyHTML.from_fragment()
        |> LazyHTML.to_tree(sort_attributes: true, skip_whitespace_nodes: true)

    test "with slot content" do
      patch = render_component(&PatchTagWithContent.render/1, __context__: %{})
      tag = render_component(&LinkTagWithContent.render/1, __context__: %{})

      assert patch =~ "<span>inner</span>"
      assert normalise(patch) == normalise(tag)
    end

    test "without slot content" do
      patch = render_component(&PatchTag.render/1, __context__: %{})
      tag = render_component(&LinkTag.render/1, __context__: %{})

      assert patch =~ "the label"
      assert normalise(patch) == normalise(tag)
    end
  end

  describe "the element that sends an event, once the socket is connected" do
    defp render_span(opts) do
      render_link(
        "/some/path",
        Keyword.merge(
          [event_handler: "Some:event", __context__: %{socket_connected?: true}],
          opts
        )
      )
    end

    test "keeps an aria-label passed in opts, with no label" do
      html = render_span(label: nil, opts: ["aria-label": "explicit"])

      assert html =~ "<span"
      assert attr(html, "aria-label") == ["explicit"]
    end

    test "gives an aria-label passed in opts priority over the label" do
      assert attr(render_span(opts: ["aria-label": "explicit"]), "aria-label") == ["explicit"]
    end

    test "uses the label when opts have none" do
      html = render_span([])

      assert html =~ "<span"
      assert attr(html, "aria-label") == ["the label"]
    end
  end

  describe "aria-label" do
    # one per way of rendering: live patch, plain href (http), and plain anchor (custom scheme)
    for to <- ["/some/path", "https://example.com/thing", "bonfire://some/thing"] do
      test "one passed in opts is kept when there is no label, for #{to}" do
        html = render_link(unquote(to), label: nil, opts: ["aria-label": "explicit"])

        assert aria_labels(html) == ["explicit"]
      end

      test "one passed in opts takes priority over the label, for #{to}" do
        html = render_link(unquote(to), opts: ["aria-label": "explicit"])

        assert aria_labels(html) == ["explicit"]
      end

      test "the label is used when opts have none, for #{to}" do
        assert aria_labels(render_link(unquote(to), [])) == ["the label"]
      end
    end
  end
end
