defmodule Bonfire.UI.Common.ContextUnchangedTest do
  @moduledoc """
  The render wrapper in `Bonfire.UI.Common.Web` writes a `tree_hash` into `__context__` on every render. That write must not count as a change of the context, or every child is rendered (and every stateful child updated) again whatever changed in the parent. See https://github.com/bonfire-networks/bonfire-app/issues/2746
  """
  use Bonfire.UI.Common.ConnCase, async: true

  @moduletag :ui

  import Phoenix.LiveViewTest

  defmodule Leaf do
    use Bonfire.UI.Common.Web, :stateless_component

    prop name, :string, default: ""

    # shows the hash the way `LinkLive` reads it for its DOM id
    def render(assigns),
      do: ~F"<b>name:{@name} who:{@__context__[:who]} tree:{@__context__[:tree_hash]}</b>"
  end

  defmodule SurfaceParent do
    use Bonfire.UI.Common.Web, :stateless_component

    prop name, :string, default: ""

    def render(assigns), do: ~F"<p><Leaf name={@name} /></p>"
  end

  defmodule HeexParent do
    use Bonfire.UI.Common.Web, :live_component

    def render(assigns), do: ~H"<div><Leaf.render name={@name} /></div>"
  end

  defmodule SurfaceWithId do
    use Bonfire.UI.Common.Web, :stateless_component

    prop id, :string

    def render(assigns), do: ~F|<p><Leaf name="fixed" /></p>|
  end

  defmodule HeexParentOfId do
    use Bonfire.UI.Common.Web, :live_component

    def render(assigns), do: ~H"<div><SurfaceWithId.render id={@item} /></div>"
  end

  defmodule StatefulChild do
    use Bonfire.UI.Common.Web, :stateful_component

    data updates, :integer, default: 0

    def update(assigns, socket) do
      {:ok, socket |> assign(assigns) |> assign(updates: socket.assigns.updates + 1)}
    end

    def render(assigns),
      do: ~F"<div id={@id}>updates:{@updates} who:{@__context__[:who]}</div>"
  end

  defmodule StatefulParent do
    use Bonfire.UI.Common.Web, :stateful_component

    prop count, :integer, default: 0

    def render(assigns),
      do: ~F|<div id={@id}>count:{@count} <StatefulChild id="child" /></div>|
  end

  defmodule HostLive do
    # a bare LiveView, so that the only render wrapper at work is the stateful parent's
    use Phoenix.LiveView

    def mount(_params, _session, socket),
      do: {:ok, Phoenix.Component.assign(socket, :__context__, %{who: "ana"})}

    def handle_info(:change_count, socket) do
      send_update(StatefulParent, id: "parent", count: 1)
      {:noreply, socket}
    end

    def handle_info(:change_context, socket),
      do: {:noreply, SurfContext.put(socket, who: "bo")}

    def render(assigns) do
      ~H"""
      <.live_component module={StatefulParent} id="parent" __context__={@__context__} />
      """
    end
  end

  # what LiveView would send for this render, as text: "" when no part is rendered again
  defp sent(module, assigns, changed) do
    %{id: "x", __context__: %{who: "ana"}}
    |> Map.merge(assigns)
    |> Map.put(:__changed__, changed)
    |> module.render()
    |> sent_text()
  end

  defp sent_text(nil), do: ""

  defp sent_text(%Phoenix.LiveView.Rendered{dynamic: dynamic}),
    do: true |> dynamic.() |> Enum.map_join(" ", &sent_text/1)

  defp sent_text(other), do: other |> Phoenix.HTML.Safe.to_iodata() |> IO.iodata_to_binary()

  for parent <- [SurfaceParent, HeexParent] do
    describe "#{inspect(parent)}" do
      @parent parent

      test "sends its child on the first render" do
        assert sent(@parent, %{name: "a"}, nil) =~ "a ana"
      end

      test "sends nothing when nothing changed" do
        assert String.trim(sent(@parent, %{name: "a"}, %{})) == ""
      end

      test "sends its child when the context changed" do
        assert sent(@parent, %{name: "a"}, %{__context__: %{who: "bo"}}) =~ "ana"
      end

      test "sends its child when a prop changed" do
        assert sent(@parent, %{name: "a"}, %{name: true}) =~ "a"
      end
    end
  end

  test "a new `id` reaches the hash of what is below, also when called from HEEx" do
    hash = fn text -> text |> String.split() |> List.last() end

    first = hash.(sent(HeexParentOfId, %{item: "one"}, nil))
    fresh = hash.(sent(HeexParentOfId, %{item: "two"}, nil))
    assert first != fresh

    assert sent(HeexParentOfId, %{item: "two"}, %{item: true}) =~ fresh
  end

  describe "a stateful child in a live page" do
    setup do
      {:ok, view, _html} = live_isolated(conn(), HostLive)
      assert render(view) =~ "updates:1 who:ana"
      {:ok, view: view}
    end

    test "isn't updated when its parent changes something else", %{view: view} do
      send(view.pid, :change_count)
      # the first call lets the page handle the message, the second the `send_update` it made
      render(view)
      html = render(view)

      assert html =~ "count:1"
      assert html =~ "updates:1 who:ana"
    end

    test "is updated when the context changes", %{view: view} do
      send(view.pid, :change_context)

      assert render(view) =~ "updates:2 who:bo"
    end
  end
end
