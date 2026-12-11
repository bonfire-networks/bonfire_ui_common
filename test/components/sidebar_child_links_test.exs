defmodule Bonfire.UI.Common.SidebarChildLinksTest do
  @moduledoc """
  The parent link of a sidebar row with the links under it, folded away in a `<details>` that is open when the parent or one of them is the current page. The groups sidebar and the settings sidebar share it.
  """
  use Bonfire.UI.Common.ConnCase, async: true

  import Phoenix.Component
  import Phoenix.LiveViewTest

  alias Bonfire.UI.Common.SidebarChildLinks

  defp render_row(assigns) do
    assigns = Map.merge(%{open: nil, parent_active: false}, assigns)

    rendered_to_string(~H"""
    <SidebarChildLinks.sidebar_child_links
      id="row"
      children={@children}
      open={@open}
      parent_active={@parent_active}
      summary_label="Pages under Parent"
    >
      <:parent><a id="row-parent" href="/parent">Parent</a></:parent>
      <:summary>caret</:summary>
      <:child :let={child}><a id={"row-" <> child.id} href={child.path}>{child.name}</a></:child>
    </SidebarChildLinks.sidebar_child_links>
    """)
    |> Floki.parse_document!()
  end

  defp children(active_id \\ nil) do
    for id <- ["a", "b"],
        do: %{id: id, name: "Child #{id}", path: "/parent/#{id}", active?: id == active_id}
  end

  test "renders the parent link and a link for each child, closed when none is the current page" do
    document = render_row(%{children: children()})

    assert [_] = Floki.find(document, "#row-parent")
    assert [_, _] = Floki.find(document, "details ul li a")
    assert [_] = Floki.find(document, "details summary[aria-label='Pages under Parent']")
    assert [] == Floki.find(document, "details[open]")
  end

  test "is open when a child is the current page" do
    assert [_] = Floki.find(render_row(%{children: children("b")}), "details[open]")
  end

  test "is open when the parent is the current page" do
    assert [_] =
             Floki.find(
               render_row(%{children: children(), parent_active: true}),
               "details[open]"
             )
  end

  test "an `open:` given by the caller wins" do
    assert [_] = Floki.find(render_row(%{children: children(), open: true}), "details[open]")
    assert [] == Floki.find(render_row(%{children: children("a"), open: false}), "details[open]")
  end

  test "a parent with no children has the link and no disclosure" do
    document = render_row(%{children: []})

    assert [_] = Floki.find(document, "#row-parent")
    assert [] == Floki.find(document, "details")
  end
end
