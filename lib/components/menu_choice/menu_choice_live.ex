defmodule Bonfire.UI.Common.MenuChoiceLive do
  @moduledoc """
  One choice in a `Dropdown` that lists alternatives (where to post, who can see it): icon, label, an optional line explaining it, and a check mark on the chosen one. The choice is announced through `aria-pressed`, so callers never style it themselves.

  ## Example

      <Bonfire.UI.Common.MenuChoiceLive
        icon="ph:globe-duotone"
        label={l("Public")}
        description={l("Visible to everyone.")}
        selected?={@audience == "public"}
        event="select_audience"
        value="public"
        event_target={@myself}
      />
  """
  use Bonfire.UI.Common.Web, :stateless_component

  prop label, :string, required: true
  prop description, :string, default: nil
  prop icon, :string, default: nil
  prop selected?, :boolean, default: false

  @doc "The event sent when chosen, with `value` as its `id` param."
  prop event, :string, required: true
  prop value, :any, default: nil
  prop event_target, :any, default: nil

  @doc "Leave the menu open after choosing, for lists where several can be on (see `close_on_select` in `DropdownLive`)."
  prop keep_open, :boolean, default: false

  @doc "Indent under the choice above, e.g. a group's topics."
  prop nested, :boolean, default: false

  @doc "Leave room at the end for the arrow the caller puts over this row. Without it, the check mark takes the arrow's place, so the two line up down the list."
  prop arrow_room, :boolean, default: false

  @doc "Extra attributes, e.g. a `data-role`."
  prop opts, :any, default: []

  @doc "Shown in place of `icon`, e.g. a group's avatar. Keep it to the icon's size (`size-5`) so labels stay aligned."
  slot visual
end
