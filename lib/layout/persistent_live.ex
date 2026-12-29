defmodule Bonfire.UI.Common.PersistentLive do
  use Bonfire.UI.Common.Web, :surface_live_view_child
  use Arrows
  # alias Bonfire.UI.Common.SmartInputLive
  alias Bonfire.UI.Common.Presence

  # @session_key :csrf_token
  @session_key :csrf_socket_token

  # Composer state owned by this sticky process — must not be overwritten by `__context__`
  # copies merged in on navigation (pages assign_global their own default `to_boundaries`,
  # and `assign_global` also writes top-level assigns, which would reset the user's
  # selection). Only mutated via `{:smart_input, ...}` or `{:assign_global, ...}` messages.
  @composer_state_context_keys [
    :to_boundaries,
    :to_circles,
    :exclude_circles,
    :context_id,
    :context_group,
    :smart_input_opts,
    :smart_input_component
  ]

  # on_mount {Bonfire.UI.Common.LivePlugs.Helpers, [Bonfire.UI.Me.LivePlugs.LoadCurrentUser]}

  def sticky_badges do
    # TODO: get from config or behaviour registry?
    [:notifications, :inbox]
  end

  def feed_key(:notifications), do: :notifications_id
  def feed_key(:inbox), do: :inbox_id

  def mount(_params, session, socket) do
    raw_session = session

    # TEMP: monitor memory used by the LV and children
    # Bonfire.Common.MemoryMonitor.start_link(__MODULE__)

    socket_connected? = socket_connected?(socket)

    connect_params =
      if(socket_connected?,
        do: Phoenix.LiveView.get_connect_params(socket) |> debug("connect_params"),
        else: %{}
      )

    session =
      input_to_atoms(session, also_discard_unknown_nested_keys: false)
      |> debug("data from session")

    # get from csrf_socket_token from Phoenix.LiveView.get_connect_params(socket)
    presence_token =
      (connect_params["_csrf_token"] || session[:context][@session_key])
      |> debug("presence_token")

    # subscribe
    # presence_token
    # |> PubSub.subscribe(socket)

    socket =
      socket
      #  |> debug("socket before assigns")
      |> assign(Map.drop(session, [:context]))
      |> assign_global((session[:context] || %{}) |> debug("persistent_context from session"))
      # this is the LiveView the notification component lives in, and it reads its own connect params: the sticky child does not inherit the parent's context, so what the main view folded in is not here
      |> assign_global(
        client_push_active: Bonfire.UI.Common.Notifications.client_push_active(connect_params)
      )

      #  |> assign_new(
      #    :__context__,
      #    fn 
      #     previous_context ->
      #       # NOTE: cannot `assign_new/3` to copy the assign from parent LV for sticky child views, see https://hexdocs.pm/phoenix_live_view/Phoenix.Component.html#assign_new/3-when-connected
      #       Map.merge(session[:context] || %{}, previous_context || %{})
      #       |> Map.merge(%{
      #         socket_connected?: socket_connected?
      #       })
      #       |> debug("merged persistent_context")
      #    end
      #  )
      |> assign_defaults()
      |> assign_persistent_locale_from_session(raw_session)
      |> Presence.present!(%{@session_key => presence_token})
      |> debug("socket prepared via session")

    if initial_parent_pid = session[:context][:initial_parent_pid] do
      debug(
        initial_parent_pid,
        "ask the parent LV to send its context to us, so we don't need to load from DB again"
      )

      send(initial_parent_pid, {:persistent_live_context_request, self()})
    else
      debug(
        "no initial_parent_pid or not connected, so skip asking parent LV to send its context to us"
      )
    end

    {:ok, socket, layout: false}
  end

  # defp do_update(%{to_circles: new_to_circles} = assigns, socket) do
  #   {:ok,
  #    socket
  #    |> assign(assigns)
  #    |> assign(:to_circles, new_to_circles)
  #    |> assign_global(
  #      _already_live_selected_:
  #        Enum.uniq(e(assigns(socket), :__context, :_already_live_selected_, []) ++ [:to_circles])
  #    )
  #   }
  # end

  # def handle_info(:clear_flash, socket) do
  #   {:noreply,  socket |> clear_flash()}
  # end

  defp assign_defaults(socket, fun \\ &assign_new/3) do
    current_user_id = current_user_id(socket)

    current_user =
      current_user(socket) ||
        if current_user_id,
          do:
            maybe_apply(Bonfire.UI.Me.LivePlugs.LoadCurrentUser, :get_current, [
              current_user_id,
              assigns(socket)[:current_account_id]
            ])

    socket
    |> assign_global(:current_user, current_user)
    # Classic rows or the Tiles grid; Customize › Look changes it live with `{:assign_persistent_self, %{nav_layout: _}}`
    |> fun.(:nav_layout, fn ->
      Bonfire.UI.Common.NavTilesLive.nav_layout(%{current_user: current_user})
    end)
    |> fun.(:showing_within, fn -> nil end)
    |> fun.(:context_id, fn -> nil end)
    # |> fun.(:reply_to_id, fn -> nil end)
    # |> fun.(:create_object_type, fn -> nil end)
    |> fun.(:to_boundaries, fn -> [] end)
    |> fun.(:to_circles, fn -> [] end)
    |> fun.(:context_group, fn -> nil end)
    |> fun.(:smart_input_opts, fn -> %{} end)
    # |> fun.(:showing_within, fn -> nil end)
    |> fun.(:thread_mode, fn -> nil end)
    |> fun.(:page, fn -> nil end)
    # |> fun.(:page_title, fn -> nil end)
    |> fun.(:selected_tab, fn -> nil end)
    |> fun.(:activity_inception, fn -> nil end)
    # |> fun.(:title_open, fn -> nil end)
    |> fun.(:title_prompt, fn -> nil end)
    |> fun.(:preloaded_recipients, fn -> nil end)
    |> fun.(:locales, fn -> nil end)

    # |> fun.(:without_sidebar, fn -> nil end)
    # |> fun.(:without_secondary_widgets, fn -> nil end)
    #  |> fun.(:nav_items, fn -> nil end)
    # |> fun.(:sidebar_widgets, fn -> [] end)

    #  |> fun.(:page_header_aside, fn -> nil end)
    #  |> fun.(:custom_page_header, fn -> nil end)
    # |> fun.(:root_flash, fn -> nil end)
  end

  def maybe_send_assigns(assigns) do
    # send(self(), {:assign_persistent_self, persistent_assigns_filter(assigns)})
    maybe_send(assigns[:__context__] || assigns, persistent_assigns_filter(assigns))
  end

  @doc """
  Set assigns for the persistent view
  """
  def set(context, assigns) do
    persistent_assigns_filter(assigns)
    |> maybe_send(context, ...)
  end

  def notify(context, attrs) do
    maybe_send(context, {:notification, %{notification: attrs, parent_pid: self()}})
  end

  defp persistent_assigns_filter(assigns) do
    assigns
    # |> debug("pre-filtering")
    |> Map.new()
    |> Map.take([
      :showing_within,
      # :reply_to_id,
      # :context_id,
      # :create_object_type,
      # :smart_input_component,
      :thread_mode,
      # :without_sidebar,
      # :without_secondary_widgets,
      # :to_boundaries,
      # :to_circles,
      :smart_input_opts,
      # :nav_items,
      # :custom_page_header,
      # :page_header_aside,
      # :root_flash,
      # :sidebar_widgets,
      :page,
      # :page_title,
      :selected_tab,
      :locale,
      :locales
    ])
    |> clear_previous_tab()
    |> Map.put(
      :__context__,
      Enum.into(assigns[:__context__] || %{}, %{sticky: true, parent_pid: self()})
      |> Map.drop(@composer_state_context_keys)
    )
    |> debug("persistent assigns filtered")
  end

  # the sticky view merges what it is sent, so a page that has no `selected_tab` would keep the one of the page before it, and the nav would mark both as current. A partial update, which has no `page`, leaves the tab alone
  defp clear_previous_tab(%{page: _} = assigns), do: Map.put_new(assigns, :selected_tab, nil)
  defp clear_previous_tab(assigns), do: assigns

  def maybe_send(%{assigns: %{__context__: context}} = _socket, assigns),
    do: maybe_send(context, assigns)

  def maybe_send(%{__context__: context} = _socket_assigns, assigns),
    do: maybe_send(context, assigns)

  def maybe_send(context, assigns) do
    debug(assigns, "send persistent assigns")

    case e(context, :sticky, nil) do
      true ->
        debug("already in PersistentLive process")
        send(self(), {:assign_persistent_self, assigns})
        true

      _ ->
        cond do
          # only a LIVE pid: a `send/2` to a dead one fails silently and would drop what the presence route below still delivers
          persistent_child_pid = live_child_pid(context) ->
            debug(
              persistent_child_pid,
              "send to PersistentLive liveview process with persistent_child_pid"
            )

            send(persistent_child_pid, {:assign_persistent_self, assigns})

            true

          presence_token = e(context, @session_key, nil) ->
            debug(presence_token, "send to PersistentLive liveview process with presence_token")

            user_id =
              (current_user_id(context) || current_user_id(assigns))
              |> debug("send to user_id")

            try_send_self(user_id, presence_token, assigns)

            # PubSub.broadcast(presence_token, {:assign_persistent_self, assigns})

            true

          true ->
            debug(
              context,
              "no `#{@session_key}` value available in context so can't send to sticky LV (if used)"
            )

            nil
        end
    end
  end

  # the page and its sticky child are two LiveView processes of one socket, so on the same node, and `Process.alive?/1` answers truthfully for the pid
  # from the context the child was sent, else from this process, where the page keeps the pid its child announced (`LiveHandlers.handle_info({:persistent_live_context_request, _}, …)`). A call from another process, such as an async task, has neither, and takes the Presence route instead
  defp live_child_pid(context) do
    case e(context, :persistent_child_pid, nil) || Process.get(:persistent_child_pid) do
      pid when is_pid(pid) -> if Process.alive?(pid), do: pid
      _ -> nil
    end
  end

  defp try_send_self(user_id, session_id, assigns, attempt \\ 1) do
    debug(session_id, "find a presence for session")

    presences =
      (Presence.present_meta(user_id) || [])
      |> debug("present_meta - attempt ##{attempt}")
      |> Enum.filter(fn
        %{@session_key => presence_session_id} when presence_session_id == session_id -> true
        _ -> false
      end)

    # |> List.first()
    # |> e(:pid, nil)
    # |> debug("PID present for session")

    if presences != [] do
      # FIXME: this sends to every open Bonfire tab in the current browser
      Enum.map(
        presences,
        &(send(&1.pid, {:assign_persistent_self, assigns})
          |> debug("send to PersistentLive view"))
      )
    else
      if attempt < 10 do
        Process.send_after(
          self(),
          {__MODULE__, {:try_send_self, [user_id, session_id, assigns, attempt + 1]}},
          200
        )
        |> debug("send_after to self, to check again for the PID until found")
      else
        warn("give up sending assigns to PersistentLive since we can't find the PID in Presence")
      end
    end
  end

  def handle_info({:try_send_self, [user_id, session_id, assigns, attempt]}, socket) do
    try_send_self(user_id, session_id, assigns, attempt)

    {:noreply, socket}
  end

  def handle_info({:assign_persistent_self, {:smart_input, assigns}}, socket) do
    assigns_map = assigns |> Map.new()

    # Extract and normalize smart_input_opts
    smart_input_opts = Map.get(assigns_map, :smart_input_opts, %{})

    smart_input_opts =
      if is_list(smart_input_opts), do: Map.new(smart_input_opts), else: smart_input_opts

    # Derive show_cw/show_sensitive for server-controlled visibility
    # and determine which JS push event to send for textarea value
    hidden_cw_sensitive = %{show_cw: false, show_sensitive: false, show_summary: false}

    {smart_input_opts, push_action} =
      cond do
        assigns_map[:reset_smart_input] ->
          {Map.merge(smart_input_opts, hidden_cw_sensitive), :reset}

        is_binary(smart_input_opts[:cw]) and smart_input_opts[:cw] != "" ->
          {Map.merge(smart_input_opts, %{
             show_cw: true,
             show_sensitive:
               smart_input_opts[:inherit_sensitive] || smart_input_opts[:show_sensitive] || false
           }), :set_cw}

        # an explicit `show_sensitive: true` (eg. a reply in a group marked sensitive) is kept, with no CW text
        Map.has_key?(smart_input_opts, :cw) ->
          {Map.merge(
             smart_input_opts,
             %{hidden_cw_sensitive | show_sensitive: smart_input_opts[:show_sensitive] == true}
           ), :clear_cw}

        true ->
          {smart_input_opts, :none}
      end

    # Promote to_circles from smart_input_opts to top-level so SmartInputContainerLive
    # receives it as the @to_circles prop (not just nested inside @smart_input_opts)
    enriched =
      assigns_map
      |> Map.put(:smart_input_opts, smart_input_opts)
      |> Map.put_new(:smart_input_component, nil)
      |> then(fn m ->
        m
        |> then(fn m ->
          case Map.get(smart_input_opts, :to_circles) do
            nil -> m
            circles -> Map.put_new(m, :to_circles, circles)
          end
        end)
        |> then(fn m ->
          case Map.get(smart_input_opts, :to_boundaries) do
            nil -> m
            boundaries -> Map.put_new(m, :to_boundaries, boundaries)
          end
        end)
        # Sync context_id: an explicit value in opts or assigns wins (incl. explicit nil,
        # eg. from choosing "Your profile" or a reset); with no signal, an open composer keeps its
        # current destination instead of losing it
        |> then(fn m ->
          cond do
            Map.has_key?(smart_input_opts, :context_id) ->
              Map.put(m, :context_id, smart_input_opts[:context_id])

            Map.has_key?(m, :context_id) ->
              m

            e(assigns(socket), :smart_input_opts, :open, nil) == true ->
              m

            true ->
              Map.put(m, :context_id, nil)
          end
        end)
      end)

    # the reset is pushed below: the container must not ask for a second one
    maybe_send_update(
      Bonfire.UI.Common.SmartInputContainerLive,
      :smart_input,
      if(push_action == :reset, do: Map.put(enriched, :reset_events_pushed, true), else: enriched)
    )

    # Also assign to PersistentLive's own socket so re-renders pass correct values
    # to SmartInputContainerLive via the template (persistent_live.sface)
    socket =
      socket
      |> assign(
        Map.take(enriched, [
          :to_circles,
          :to_boundaries,
          :context_id,
          :context_group,
          :smart_input_opts,
          :smart_input_component
        ])
      )

    # Push JS events for textarea value manipulation and composer visibility
    # a reset already pushed with the caller's reply (do_extra_reset_input/1) is not pushed again
    socket =
      case if(assigns_map[:reset_events_pushed], do: :none, else: push_action) do
        :reset ->
          socket
          |> Phoenix.LiveView.push_event("smart_input:reset", %{})
          |> Phoenix.LiveView.push_event("smart_input:reset_sensitive", %{})

        :set_cw ->
          socket
          |> Phoenix.LiveView.push_event("smart_input:set_cw", %{cw: smart_input_opts[:cw]})

        :clear_cw ->
          socket
          |> Phoenix.LiveView.push_event("smart_input:clear_cw", %{})

        :none ->
          socket
      end

    # Open/close the composer via JS (needed because translate-y-100 may have been
    # added client-side by JS.add_class which server re-renders can't remove)
    socket =
      cond do
        smart_input_opts[:open] == true ->
          open_js =
            %JS{}
            |> JS.remove_class("translate-y-100", to: "#smart_input_container")
            |> JS.show(to: "#composer_container", display: "flex")

          Phoenix.LiveView.push_event(socket, "js-exec", %{
            to: "#smart_input_container",
            js: Jason.encode!(open_js.ops)
          })

        # a reset closes it (a post published, a draft discarded): submitting/1 no longer hides it
        push_action == :reset ->
          Phoenix.LiveView.push_event(socket, "js-exec", %{
            to: "#smart_input_container",
            js: Jason.encode!(JS.add_class("translate-y-100", to: "#smart_input_container").ops)
          })

        true ->
          socket
      end

    {:noreply, socket}
  end

  def handle_info({:assign_persistent_self, {:media_player, assigns}}, socket) do
    debug("forward assigns from PersistentLive to the media_player_modal stateful component")

    maybe_send_update(Bonfire.UI.Common.ReusableModalLive, "media_player_modal", assigns)

    {:noreply, socket}
  end

  def handle_info({:assign_persistent_self, {:notification, assigns}}, socket) do
    debug("forward assigns from PersistentLive to the NotificationLive stateful component")

    maybe_send_update(Bonfire.UI.Common.NotificationLive, :notification, assigns)

    {:noreply, socket}
  end

  # heavy-load notices from `Bonfire.Common.Overload`: this sticky process holds the i=2 NotificationLive's "bonfire:overload" subscription (it persists across navigations), but has no catch-all handle_info, so route to the shared handler rather than crash
  def handle_info({:overload_notice, _} = blob, socket),
    do: Bonfire.UI.Common.LiveHandlers.handle_info(blob, socket, __MODULE__)

  def handle_info({:overload_transition, _} = blob, socket),
    do: Bonfire.UI.Common.LiveHandlers.handle_info(blob, socket, __MODULE__)

  # the groups sidebar in this sticky process subscribes to pin changes (`Bonfire.Social.Pins.pins_topic/1`), and there's no catch-all handle_info, so route them to the shared handler rather than crash
  def handle_info({{Bonfire.Social.Pins.LiveHandler, :pins_changed}, _} = blob, socket),
    do: Bonfire.UI.Common.LiveHandlers.handle_info(blob, socket, __MODULE__)

  # a follow or join button shown pending in this sticky process listens for the answer (`Bonfire.Social.Requests.answered_topic/2`), and there's no catch-all handle_info, so route it to the shared handler rather than crash
  def handle_info({{Bonfire.UI.Common.ComponentID, :send_updates}, _} = blob, socket),
    do: Bonfire.UI.Common.LiveHandlers.handle_info(blob, socket, __MODULE__)

  def handle_info({{Bonfire.Classify.LiveHandler, :refresh_membership}, _} = blob, socket),
    do: Bonfire.UI.Common.LiveHandlers.handle_info(blob, socket, __MODULE__)

  # the groups sidebar in this sticky process listens to the feeds of the groups and topics it shows or the user follows, to move them up when something is posted (`Bonfire.UI.Groups.LiveHandler`); no other feed is subscribed to here, and there's no catch-all handle_info, so this would otherwise crash it
  def handle_info({{Bonfire.Social.Feeds, :new_activity}, data}, socket) do
    maybe_apply(Bonfire.UI.Groups.LiveHandler, :handle_info, [{:new_activity, data}, socket])

    {:noreply, socket}
  end

  # a membership changed in the page LV → tell the groups sidebar in this sticky process to recompute
  # (resolved via the ComponentID alias the sidebar registers under the user, see SidebarGroupsLive)
  def handle_info({:assign_persistent_self, {:sidebar_groups, %{user_id: user_id}}}, socket) do
    maybe_apply(Bonfire.UI.Common.ComponentID, :send_updates, [
      Bonfire.UI.Groups.SidebarGroupsLive,
      user_id,
      %{reload_pins: true}
    ])

    {:noreply, socket}
  end

  def handle_info({:assign_persistent_self, assigns}, socket) do
    context = Map.merge(assigns(socket)[:__context__] || %{}, assigns[:__context__] || %{})
    prev_opts = assigns(socket)[:smart_input_opts]

    socket =
      socket
      |> assign(assigns)
      |> assign_global(Map.drop(context, @composer_state_context_keys))
      |> assign_persistent_locale(assigns, context)

    # When smart_input_opts changes via page navigation, sync context_id from it
    # so stale group context gets cleared when navigating away — unless the composer
    # is open: an open draft keeps its picked destination (a clone_context boundary
    # cannot resolve without it, silently mis-scoping the post)
    socket =
      if Map.has_key?(assigns, :smart_input_opts) do
        opts = assigns[:smart_input_opts] || %{}
        opts = if is_list(opts), do: Map.new(opts), else: opts

        case Map.get(opts, :context_id) do
          nil ->
            if e(prev_opts, :open, nil) == true,
              do: socket,
              else: assign(socket, context_id: nil, context_group: nil)

          context_id ->
            assign(socket, :context_id, context_id)
        end
      else
        socket
      end

    {:noreply, socket}
  end

  # Handle request from SmartInputContainerLive to push reset events
  # (needed when maybe_send fails and falls back to direct component update)
  def handle_info({:push_smart_input_reset_events}, socket) do
    {:noreply,
     socket
     |> Phoenix.LiveView.push_event("smart_input:reset", %{})
     |> Phoenix.LiveView.push_event("smart_input:reset_sensitive", %{})}
  end

  def handle_info({:process_put, key, value}, socket) do
    Process.put(key, value)
    {:noreply, socket}
  end

  def handle_info({:process_put_many, entries}, socket)
      when is_list(entries) or is_map(entries) do
    Enum.each(entries, fn {key, value} -> Process.put(key, value) end)
    {:noreply, socket}
  end

  def handle_call({:process_get, key, default}, _from, socket) do
    value =
      case Process.get(key, :__not_found__) do
        :__not_found__ -> Map.get(socket.assigns, key, default)
        found -> found
      end

    {:reply, value, socket}
  end

  def handle_call(other, _from, socket) do
    debug(other, "PersistentLive handle_call fallback (not handled by default)")
    {:reply, :unhandled, socket}
  end

  defp assign_persistent_locale_from_session(socket, session) do
    with {:ok, socket} <- Bonfire.UI.Common.LivePlugs.Locale.mount(%{}, session || %{}, socket) do
      socket

      # TODO: `Locale.mount/3` only returns `{:ok, socket}`, so there is nothing left for an else arm
      # else
      #   _ -> socket
    end
  end

  defp assign_persistent_locale(socket, assigns, context) do
    case assigns[:locale] || context[:locale] || assigns[:locales] || context[:locales] do
      nil -> socket
      locale_or_locales -> assign_persistent_locale(socket, locale_or_locales)
    end
  end

  defp assign_persistent_locale(socket, locale_or_locales) do
    Bonfire.UI.Common.LivePlugs.Locale.assign_put_locale(locale_or_locales, socket)
  end
end
