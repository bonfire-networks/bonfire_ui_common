defmodule Bonfire.UI.Common.SidebarChildLinks do
  @moduledoc """
  A sidebar row's link with the links under it, folded away in a `<details>`: the groups sidebar shows a group's topics so, the settings sidebar a page's sub-pages.

  The caller gives the parent link (`:parent`), what sits in the disclosure button (`:summary`) and how a child renders (`:child`, given each item of `children`). The disclosure is open when the parent or a child is the current page (`parent_active` and a child's `active?`), unless the caller says otherwise with `open`. With no children there is no disclosure, only the parent link.

      <.sidebar_child_links id="row" children={@pages} parent_active={@active?} summary_label="Pages">
        <:parent><LinkLive to={@path}>{@name}</LinkLive></:parent>
        <:summary><span>caret</span></:summary>
        <:child :let={page}><LinkLive to={page.path}>{page.name}</LinkLive></:child>
      </.sidebar_child_links>
  """
  use Phoenix.Component

  attr :id, :string, required: true, doc: "The id of the disclosure"
  attr :children, :list, default: [], doc: "Maps, each with `active?` to tell the current page"
  attr :parent_active, :boolean, default: false
  attr :open, :boolean, default: nil, doc: "Forces the disclosure open or closed"
  attr :summary_label, :string, default: nil
  attr :class, :any, default: "group/sidebar-group !block"
  attr :summary_class, :any, default: nil
  attr :list_class, :any, default: "sidebar-child-list"
  attr :list_role, :string, default: "sidebar-topics", doc: "The `data-role` of the list"
  attr :item_class, :any, default: "!block w-full min-w-0 !pl-10 lg:!pl-12"

  slot :parent
  slot :summary
  slot :child

  def sidebar_child_links(assigns) do
    assigns =
      assign(
        assigns,
        :expanded?,
        if(is_nil(assigns.open),
          do: assigns.parent_active or Enum.any?(assigns.children, & &1[:active?]),
          else: assigns.open
        )
      )

    ~H"""
    {render_slot(@parent)}
    <details :if={@children != []} id={@id} open={@expanded?} class={@class}>
      <summary aria-label={@summary_label} class={@summary_class}>
        {render_slot(@summary)}
      </summary>
      <ul data-role={@list_role} class={@list_class}>
        <li :for={child <- @children} class={@item_class}>
          {render_slot(@child, child)}
        </li>
      </ul>
    </details>
    """
  end
end
