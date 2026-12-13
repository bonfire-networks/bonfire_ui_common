defmodule Bonfire.UI.Common.SidebarSectionDividerLive do
  @moduledoc "Keeps the instance's section divider consistent across sidebar sections."
  use Bonfire.UI.Common.Web, :stateless_component

  # declared with the divider's own component, as several templates read it; the "custom" image stays on the configuration tab
  Settings.declare_key([:ui, :sidebar, :section_divider],
    category: :interface,
    name: l("Sidebar section divider"),
    description:
      l("Add a visual separator between sidebar navigation sections (Feeds, Circles, Groups)."),
    scopes: [:instance],
    access: [read: :edit],
    type: {:enum, [:none, :line, :custom]},
    labels: %{none: l("None"), line: l("Line"), custom: l("Custom image")}
  )
end
