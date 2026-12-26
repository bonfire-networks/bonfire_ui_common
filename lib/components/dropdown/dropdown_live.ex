defmodule Bonfire.UI.Common.DropdownLive do
  @moduledoc """
  The single, standard dropdown / popover menu for Bonfire.

  Wraps the `Tooltip` JS hook (floating-ui: smart flip/shift positioning that
  escapes `overflow: hidden/clip` clipping) together with the `.dropdown-panel`
  surface, so every dropdown shares one mechanism, one look, and consistent
  accessibility wiring instead of hand-rolling the wrapper/trigger/panel each time.

  ## Example

      <Dropdown
        id={"post_more_menu_\#{id(@object)}"}
        position="bottom-end"
        trigger_class="btn btn-ghost btn-circle btn-sm"
        label={l("More actions")}
      >
        <:trigger>
          <#Icon iconify="ph:dots-three-outline-vertical-fill" class="size-4.5" />
        </:trigger>

        <li><button phx-click="...">{l("Copy link")}</button></li>
      </Dropdown>

  A hover fly-out submenu:

      <Dropdown id="ext_submenu" open_on="hover" position="right-start" trigger_class="btn btn-sm btn-ghost btn-square">
        <:trigger><#Icon iconify="carbon:chevron-right" class="size-4" /></:trigger>
        ...
      </Dropdown>
  """
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "Unique DOM id — used to derive the trigger/panel ids and link them via aria."
  prop id, :string, required: true

  @doc "floating-ui placement, e.g. `bottom-end`, `top-end`, `right-start`. Sent to the hook as `data-position`."
  prop position, :string, default: "bottom-end"

  @doc "How the menu opens: `click` (default) or `hover` (for fly-out submenus). Sent to the hook as `data-trigger`."
  prop open_on, :string, default: "click"

  @doc "Set to `fixed` to position relative to the viewport — escapes `overflow: hidden/clip` ancestors."
  prop strategy, :string, default: nil

  @doc "Keep the floating panel exactly as wide as its trigger."
  prop match_trigger_width, :boolean, default: false

  @doc "Optional selector for the element that should receive focus when the panel opens."
  prop focus_on_open, :string, default: nil

  @doc "Disable floating-ui's auto-flip (keep the menu on the requested side)."
  prop no_flip, :boolean, default: false

  @doc "Below `lg`, open as a bottom sheet over a dimmed page instead of a floating panel (tooltip.js, `.dropdown-sheet` in app.css)."
  prop sheet_on_mobile, :boolean, default: false

  @doc "Open the floating panel in the browser's top layer, as `sheet_on_mobile` does for sheets, and keep it inside the window. For a trigger in a container that clips or covers the panel (`overflow: hidden`, `transform`, stacking), where `strategy=\"fixed\"` is not enough."
  prop top_layer, :boolean, default: false

  @doc "Close the panel when an actionable element inside it is clicked — for select-style dropdowns. An element with `data-keep-open` leaves it open."
  prop close_on_select, :boolean, default: false

  @doc "Extra classes on the hook wrapper (always includes `relative`), e.g. `w-full`."
  prop wrapper_class, :css_class, default: nil

  @doc "Classes for the trigger button, e.g. `btn btn-ghost btn-circle btn-sm`."
  prop trigger_class, :css_class, default: nil

  @doc "Expand a compact trigger's usable area to 44px without changing its visual size."
  prop expanded_touch_target, :boolean, default: false

  @doc "Extra classes appended to the panel's standard `tooltip menu dropdown-panel`, e.g. `!pt-0   divide-hair divide-secondary` or `!w-72`."
  prop panel_class, :css_class, default: nil

  @doc "Render the panel as a DaisyUI `menu` list (default). Set false for a plain content panel."
  prop menu, :boolean, default: true

  @doc "Accessible label for the trigger button."
  prop label, :string, default: nil

  @doc "Extra attributes spread onto the trigger button."
  prop trigger_opts, :keyword, default: []

  @doc "Extra attributes spread onto the hook wrapper (e.g. `[\"data-id\": \"more_menu\"]`)."
  prop wrapper_opts, :keyword, default: []

  @doc "The trigger content (icon/avatar). This component wraps it in the trigger button."
  slot trigger, required: true

  @doc "The menu items (`<li>`s) or panel content."
  slot default, required: true

  @doc """
  `trigger_opts` that push `load` to the component with DOM id `target_id` the first time the dropdown `id` opens, for content that asks for its state only when shown (eg. a `lazy` bell). The trigger then drops its own `phx-click`, and LiveView keeps that removal across server patches.

      <Dropdown id="my_menu" trigger_opts={Dropdown.load_on_first_open("my_menu", "my_bell")}>
  """
  def load_on_first_open(id, target_id) do
    [
      "phx-click":
        JS.push("load", target: "##{target_id}")
        |> JS.remove_attribute("phx-click", to: "##{id}_trigger")
    ]
  end
end
