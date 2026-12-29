defmodule Bonfire.UI.Common.LivePlugs.Helpers do
  @moduledoc "Like a plug, but for a liveview"
  alias Bonfire.UI
  use UI.Common
  # alias Bonfire.UI.Common.LivePlugs

  @max_client_reading_positions 20

  def on_mount(modules, params, session, socket) when is_list(modules) do
    UI.Common.undead_on_mount(socket, fn ->
      socket =
        init_mount(params, session, socket)
        |> Phoenix.Component.assign(:on_mount_plugs, modules)

      case Enum.reduce_while(modules, {:cont, socket, []}, fn module, {_, socket, acc_opts} ->
             case maybe_apply(module, :on_mount, [:default, params, session, socket]) do
               {:halt, socket} ->
                 {:halt, {:halt, socket, acc_opts}}

               {:halt, socket, opts} ->
                 {:halt, {:halt, socket, Keyword.merge(acc_opts, opts)}}

               {:cont, socket, opts} ->
                 {:cont, {:cont, socket, Keyword.merge(acc_opts, opts)}}

               {:cont, socket} ->
                 {:cont, {:cont, socket, acc_opts}}

               %Phoenix.LiveView.Socket{} = socket ->
                 {:cont, {:cont, socket, acc_opts}}
             end
           end) do
        {:halt, socket, []} -> {:halt, socket}
        {:halt, socket, opts} -> {:halt, socket, opts}
        {:cont, socket, []} -> mount_done(socket)
        {:cont, socket, opts} -> mount_done(socket, opts)
      end
    end)
  end

  def on_mount(module, params, session, socket) when is_atom(module) do
    on_mount([module], params, session, socket)
    # UI.Common.undead_on_mount(socket, fn ->
    #   with {:cont, socket} <-
    #          init_mount(params, session, socket)
    #          |> maybe_apply(module, :on_mount, [:default, params, session, ...]) do
    #     mount_done(socket)
    #   end
    # end)
  end

  defp init_mount(:not_mounted_at_router, session, socket) do
    # for embedding views in views/components using `live_render`
    # note that these views can't contain any handle_params
    socket =
      socket
      |> Phoenix.Component.assign_new(:current_params, fn -> nil end)
      |> Phoenix.Component.assign_new(:current_url, fn -> nil end)
      |> Phoenix.Component.assign_new(:force_static, fn -> false end)

    params = socket.assigns[:current_params] || stringify_keys(session["params"])

    socket =
      assign_global(socket,
        current_url: socket.assigns[:current_url],
        force_static: socket.assigns[:force_static]
      )

    from_ok(init_socket(params, socket))
  end

  defp init_mount(params, session, socket) do
    # debug("MOUNTING SOCKET")

    with {:ok, socket} <-
           socket
           |> maybe_sentry_hook(params, session)
           |> Phoenix.LiveView.attach_hook(
             :params_to_assigns,
             :handle_params,
             &params_to_assigns/3
           )
           #  |> Phoenix.LiveView.attach_hook(
           #    :send_persistent_assigns_after_render,
           #    :after_render,
           #    &send_persistent_assigns_after_render/1
           #  )
           |> init_socket(params, ...) do
      socket
    end

    # rescue
    #   e in RuntimeError ->
    #     # workaround to `cannot attach hook with id :params_to_assigns on :handle_params because the view was not mounted at the router with the live/3 macro` on hybrid views
    #     warn(e)
    #     from_ok(init_socket(params, socket))
  end

  # the LV process has no request context from `Sentry.PlugContext` (that ran in the HTTP request process), so this sets the URL on mount and on every `handle_params`, plus breadcrumbs for events
  defp maybe_sentry_hook(socket, params, session) do
    with dsn when is_binary(dsn) <- Bonfire.Common.Errors.maybe_sentry_dsn(),
         {:cont, socket} <-
           maybe_apply(Sentry.LiveViewHook, :on_mount, [:default, params, session, socket],
             fallback_return: nil
           ) do
      socket
    else
      _ -> socket
    end
  end

  defp init_socket(params, socket) do
    current_view =
      socket.view
      |> debug()

    current_app =
      Extend.application_for_module(current_view)
      |> debug()

    current_extension =
      Bonfire.Common.ExtensionModule.extension(current_app)
      |> debug()

    socket_connected? =
      socket_connected?(socket)
      |> debug("MOUNTING #{current_view} with socket_connected?")

    # TEMP: monitor memory used by the LV and children
    # Bonfire.Common.MemoryMonitor.start_link("#{current_view} (connected? #{socket_connected?})")

    Bonfire.Common.TestInstanceRepo.maybe_declare_test_instance(socket.endpoint)

    connect_params =
      if socket_connected?, do: Phoenix.LiveView.get_connect_params(socket), else: %{}

    # LiveView counts this page's joins in `_mounts`: above 0 this mount is a reconnect, not a first visit
    socket_rejoined? = is_integer(connect_params["_mounts"]) and connect_params["_mounts"] > 0

    # the client's address: the one a trusted proxy forwards, else the socket's own peer (same rule as the `TrustedRemoteIp` plug)
    user_ip =
      if peer_data = maybe_get_connect_info(socket, :peer_data) do
        client =
          Bonfire.UI.Common.Plugs.TrustedRemoteIp.client_ip(
            peer_data.address,
            maybe_get_connect_info(socket, :x_headers)
          )

        with {:error, _e} <- :inet_parse.ntoa(client) do
          nil
        else
          ip ->
            to_string(ip)
        end
      end

    user_agent = maybe_get_connect_info(socket, :user_agent)

    {:ok,
     if(module_enabled?(Surface), do: Surface.init(socket), else: socket)
     |> assign_global(
       current_view: current_view,
       current_app: current_app,
       current_extension: current_extension,
       current_params: params,
       user_agent: user_agent,
       user_ip: user_ip,
       #  connect_params: connect_params,
       client_reading_positions: connect_param_map(connect_params["reading_pos"]),
       # `feed_rejoin` (bonfire_live.js, never stored) maps each feed on the page to the post it shows, or "" at its top: a rejoin loads those feeds in the join itself, from that post, so they don't come back empty
       client_feed_resume: connect_param_map(connect_params["feed_rejoin"]),
       client_feeds_rejoined: connect_param_names(connect_params["feed_rejoin"]),
       # `thread_rejoin` (the same, for threads) maps each thread on the page to the reply it shows and how many are loaded. Empty on a first visit, except of the page a reconnect takes the reader to from a preview (`thread_rejoin_carried`, see `carryPlaces` in rejoin_place.js)
       client_threads_rejoined:
         thread_rejoin_map(
           connect_params["thread_rejoin"],
           socket_rejoined? or connect_params["thread_rejoin_carried"] == true
         ),
       socket_rejoined?: socket_rejoined?,
       client_push_active: Bonfire.UI.Common.Notifications.client_push_active(connect_params),
       csrf_socket_token: connect_params["_csrf_token"],
       # the browser's time zone, if it's a real one (sent by bonfire_live.js), for dates worked out for the viewer (eg. "today" in feed filters); before the socket connects, the one from its cookie
       client_timezone: known_timezone(connect_params["timezone"]) || conn_timezone(socket),
       # Phoenix LV sets this on live navigations; we keep just the path so
       # the back button can `<.link navigate>` back without `history.back()`.
       last_path: live_referer_path(connect_params["_live_referer"]),
       live_action: e(assigns(socket), :live_action, nil),
       socket_connected?: socket_connected?
     )}
  end

  @doc "The zone if it is a real IANA zone name (in the time zone database), else `nil`: what a browser sends as its time zone (a connect param, or the `timezone` cookie, `Bonfire.UI.Common.Plugs.ClientTimezonePlug`) is not trusted as such."
  def known_timezone(zone) when is_binary(zone) and zone != "" do
    if Code.ensure_loaded?(Tzdata) and Tzdata.zone_exists?(zone), do: zone
  end

  def known_timezone(_), do: nil

  # `assign_new` reads the assigns of the conn in a page's first render (set by `Bonfire.UI.Common.Plugs.ClientTimezonePlug`), and gives `nil` once connected
  defp conn_timezone(socket),
    do:
      Phoenix.Component.assign_new(socket, :client_timezone, fn -> nil end).assigns.client_timezone

  defp maybe_get_connect_info(socket, key) do
    #  if current_view !=Bonfire.UI.Common.PersistentLive and
    if socket.private[:connect_info], do: Phoenix.LiveView.get_connect_info(socket, key)
  end

  defp live_referer_path(nil), do: nil

  defp live_referer_path(url) when is_binary(url) do
    case URI.parse(url) do
      %URI{path: path} when is_binary(path) -> path
      _ -> nil
    end
  end

  defp connect_param_map(%{} = params) do
    params
    |> Enum.reduce([], fn entry, acc ->
      case connect_param_entry(entry) do
        {:ok, feed_name, cursor, last_touched} -> [{feed_name, cursor, last_touched} | acc]
        :error -> acc
      end
    end)
    |> Enum.sort_by(fn {feed_name, _cursor, last_touched} -> {-last_touched, feed_name} end)
    |> Enum.take(@max_client_reading_positions)
    |> Map.new(fn {feed_name, cursor, _last_touched} -> {feed_name, cursor} end)
  end

  defp connect_param_map(_), do: %{}

  defp connect_param_names(%{} = feeds),
    do:
      feeds |> Map.keys() |> Enum.filter(&is_binary/1) |> Enum.take(@max_client_reading_positions)

  defp connect_param_names(_), do: []

  # `%{thread_id => %{reply_id: id or nil, loaded: positive integer or nil}}`, from what a browser sends, so anything else in it is dropped
  defp thread_rejoin_map(%{} = threads, true) do
    for {thread_id, %{} = place} <- Enum.take(threads, @max_client_reading_positions),
        Bonfire.Common.Types.is_ulid?(thread_id),
        into: %{} do
      reply_id = place["reply"]

      {thread_id,
       %{
         reply_id: if(Bonfire.Common.Types.is_ulid?(reply_id), do: reply_id),
         loaded: loaded_count(place["loaded"])
       }}
    end
  end

  defp thread_rejoin_map(_, _), do: %{}

  defp loaded_count(count) when is_integer(count) or is_binary(count),
    do: Bonfire.Common.Types.maybe_to_pos_integer(count)

  defp loaded_count(_), do: nil

  defp connect_param_entry({feed_name, cursor}) when is_binary(feed_name) and is_binary(cursor) do
    if Bonfire.Common.Types.is_ulid?(cursor) do
      {:ok, feed_name, cursor, 0}
    else
      :error
    end
  end

  defp connect_param_entry({feed_name, %{"value" => cursor} = params})
       when is_binary(feed_name) and is_binary(cursor) do
    if Bonfire.Common.Types.is_ulid?(cursor) do
      {:ok, feed_name, cursor, connect_param_last_touched(params)}
    else
      :error
    end
  end

  defp connect_param_entry(_), do: :error

  defp connect_param_last_touched(%{} = params) do
    case Map.get(params, "last_touched") || Map.get(params, "lastTouched") do
      value when is_integer(value) ->
        max(value, 0)

      value when is_binary(value) ->
        case Integer.parse(value) do
          {parsed, ""} -> max(parsed, 0)
          _ -> 0
        end

      _ ->
        0
    end
  end

  defp mount_done(socket, opts \\ []) do
    if not module_enabled?(socket.view, socket) do
      # check here because we need current_user
      {:halt,
       socket
       |> assign_error(
         l(
           "This feature (from extension %{app}) is disabled. You can enabled it in Settings -> Extensions ",
           app:
             e(assigns(socket), :current_extension, :name, nil) ||
               e(assigns(socket), :current_app, nil)
         )
       )
       |> redirect_to("/error/disabled")}
    else
      # tag the connected LV process for storm attribution (current_user already loaded by the
      # LivePlugs above, so the guest/user split is free — no session fetch). See StormRecorder.
      Logger.metadata(
        caller_class:
          if(Bonfire.Common.Utils.current_user_id(socket), do: :web_user, else: :web_guest)
      )

      opts =
        if socket.assigns[:__loading_screen__] do
          # Guard plugs can call the user loader's mount directly, bypassing its layout option.
          Keyword.put(opts, :layout, {Bonfire.UI.Common.LayoutView, :loading})
        else
          opts
        end

      case opts do
        [] -> {:cont, socket}
        opts -> {:cont, socket, opts}
      end
    end
  end

  # def send_persistent_assigns_after_render(socket) do
  #   maybe_send_persistent_assigns(socket)
  #   socket
  # end

  defp params_to_assigns(params, url, socket) do
    # host_uri =
    #   socket.host_uri
    #   |> debug("socket INFO")

    uri = URI.parse(url)
    # url = uri |> String.trim(to_string(host_uri)) |> String.trim("#") |> debug()
    current_url = uri.path || url

    # a modal belongs to the page it was opened on, and a patch (eg. Back) keeps the modal's component mounted
    previous_url = e(assigns(socket), :__context__, :current_url, nil)

    if previous_url && previous_url != current_url,
      do: Bonfire.UI.Common.OpenModalLive.close()

    # save the path in Process dictionary (use for e.g. by Gettext.POAnnotator)
    Process.put(:bonfire_current_url, current_url)

    # route_info =
    #   Phoenix.Router.route_info(socket.router || Bonfire.Web.Router, "GET", url, host_uri.host)
    #   |> debug("ROUTE INFO")

    socket =
      assign_default_params(params, socket,
        current_params: params,
        current_url: current_url,
        # current_route: e(route_info, :route, nil)
        force_static: params["force_render"] == "static",
        force_live: params["force_render"] == "live"
      )

    # in case we're browsing between LVs, send assigns (eg current_user to PersistentLive's process)
    # if socket_connected?(socket), do: LivePlugs.maybe_send_persistent_assigns(socket)

    # case e(route_info, :pipe_through, []) do
    #   [] -> 
    {:cont, socket}
    #   pipe_through ->
    # # WIP: run LivePlugs here (instead of, or mayebe better as a fallback) in on_mount so they can be defined by the router just like regular routes instead of in each module
    #     debug(pipe_through, "PIPE THROUGH")
    #     mounted_plugs = e(assigns(socket), :on_mount_plugs, [])
    #     |> debug("MOUNTED PLUGS")
    #     pipeline_names = Bonfire.UI.Common.LivePlugModule.pipeline_names()
    #     {:cont, socket}
    # end
  end

  defp assign_default_params(_params, socket, assigns) do
    socket
    |> assign_global(assigns)
    |> Iconify.maybe_set_favicon(
      e(assigns(socket), :current_extension, :icon, nil) ||
        e(assigns(socket), :current_extension, :emoji, nil)
    )
  end
end
