defmodule Bonfire.UI.Common.AppBannerLive do
  @moduledoc """
  The bottom card offering what this device can still do: reload into a new version of Bonfire, install it as an app, and whatever rows other extensions add (eg. push notifications from `bonfire_notify`). One card with a row each, so they never stack, and a ✕ per row.

  The reload row is the server's to know: `Bonfire.UI.Common.LivePlugs.StaticChanged` compares the assets this tab loaded with the ones deployed, each time it (re)connects. Install is the browser's to know (an install prompt waiting, or iOS needing the Share menu), so `AppBannerHook` works it out and sends `rows`.

  Other extensions add rows with `config :bonfire_ui_common, Bonfire.UI.Common.AppBannerLive, rows: [my_row: MyRowLive]`. Each is mounted as a stateful component and decides for itself whether it applies. The card shows whenever any row renders an element with `data-app-banner-row`.
  """
  use Bonfire.UI.Common.Web, :stateful_component

  @doc "Whether this tab runs assets from before the last deploy, so it needs a reload to get the new ones."
  prop static_changed, :boolean, default: false

  data reload_dismissed, :boolean, default: false

  data install, :boolean, default: false

  @doc "iOS has no install prompt, so the install row shows the Share menu steps instead of a button."
  data ios, :boolean, default: false

  def rows do
    Config.get([__MODULE__, :rows], [],
      name: l("App banner rows"),
      description: l("Rows other extensions add to the bottom card (eg. push notifications)")
    )
  end

  def handle_event("rows", params, socket) do
    {:noreply,
     assign(socket,
       install: params["install"] == true,
       ios: params["ios"] == true
     )}
  end

  # only for this page: the next deploy's (re)connect brings it back
  def handle_event("dismiss_reload", _params, socket) do
    {:noreply, assign(socket, :reload_dismissed, true)}
  end
end
