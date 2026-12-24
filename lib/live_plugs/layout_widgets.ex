defmodule Bonfire.UI.Common.LivePlugs.LayoutWidgets do
  @moduledoc """
  Assigns `layout_widgets`: the widgets a flavour shows on every page, in the right sidebar, by listing them with `config :bonfire_ui_common, Bonfire.UI.Common.LayoutLive, widgets: [sidebar: [id]]`. An admin can turn one off with `[Bonfire.UI.Common.LayoutLive, :include, id]`.

  Everyone gets what guests can see, at instance scope. The result is kept for a minute (`config :bonfire_ui_common, Bonfire.UI.Common.LivePlugs.LayoutWidgets, cache_ttl: ms`, 0 to not keep it), so an admin's change can take that long to show.
  """
  use Bonfire.UI.Common.Web, :live_plug

  alias Bonfire.Common.Cache
  alias Bonfire.Common.Config
  alias Bonfire.Common.Localise
  alias Bonfire.UI.Common.LayoutLive
  alias Bonfire.UI.Common.Widgets

  @behaviour Bonfire.UI.Common.LivePlugModule

  @place {LayoutLive, :sidebar}

  def on_mount(:default, params, session, socket) do
    with {:ok, socket} <- mount(params, session, socket) do
      {:cont, socket}
    end
  end

  def mount(_params, _session, socket),
    do: {:ok, assign_new(socket, :layout_widgets, &layout_widgets/0)}

  # listing every widget takes milliseconds and this runs on every page, so a flavour that has no such place skips it
  defp layout_widgets do
    if :sidebar in Widgets.areas(LayoutLive), do: cached_widgets(), else: []
  end

  defp cached_widgets do
    ttl = Config.get([__MODULE__, :cache_ttl], to_timeout(minute: 1))

    # the names are translated, so each language has its own entry
    key =
      "layout_widgets:#{Localise.get_locale_id()}:#{:erlang.phash2(Config.get([LayoutLive, :widgets], []))}"

    Cache.maybe_apply_cached(fn -> Widgets.for_place(@place, nil) end, [],
      cache_key: key,
      expire: ttl,
      cache: ttl != 0
    )
  end
end
