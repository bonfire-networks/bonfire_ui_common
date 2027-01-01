defmodule Bonfire.UI.Common.SmartInput.LiveHandler do
  use Bonfire.UI.Common.Web, :live_handler

  @reply_context_keys [
    :context_id,
    :to_circles,
    :to_boundaries,
    :mentions,
    :reply_destination,
    :reply_audiences
  ]

  # what `select_group_audience` replaces: the audience the composer was opened with
  @audience_keys [:to_boundaries, :to_circles, :exclude_circles]

  @doc "Keys that scope the composer to a reply target (a group/topic, specific circles, or mentions). Used to clear reply-specific state while preserving the draft."
  def reply_context_keys, do: @reply_context_keys

  def switch_smart_input_type(_type, js \\ %JS{}) do
    js
    |> JS.remove_attribute("data-hidden", to: "#smart_input_container")
    |> maximize()
    |> JS.push("Bonfire.UI.Common.SmartInput:select_smart_input",
      value: %{
        opts: encode_opts(%{open: true})
      }
    )
  end

  def show_main(js \\ %JS{}) do
    js
    |> JS.remove_attribute("data-hidden", to: "#smart_input_container")
    |> JS.show(to: "#composer_container", display: "flex")
    |> maximize()
    |> JS.push("Bonfire.UI.Common.SmartInput:select_smart_input",
      value: %{
        opts: encode_opts(%{open: true})
      }
    )
  end

  def open(js \\ %JS{}, opts \\ nil) do
    opts = opts || %{}
    # add open: true to opts
    opts = Map.merge(opts, %{open: true})

    js
    |> JS.remove_attribute("data-hidden", to: "#smart_input_container")
    |> JS.show(to: "#composer_container", display: "flex")
    |> maximize()
    # |> show_main(opts)
    |> maybe_push_opts("Bonfire.UI.Common.SmartInput:select_smart_input", opts)

    # |> maybe_push_opts("Bonfire.UI.Common.SmartInput:select_smart_input", %{open: true})
  end

  def open_type(js \\ %JS{}, component, opts \\ nil) do
    js
    |> JS.remove_attribute("data-hidden", to: "#smart_input_container")
    |> JS.show(to: "#composer_container", display: "flex")
    |> maximize()
    |> JS.show(to: ".smart_input_show_on_open")
    |> JS.push("Bonfire.UI.Common.SmartInput:select_smart_input",
      value: %{
        component: component,
        opts: encode_opts(opts)
      }
    )
  end

  @default_type_icon "ph:pencil-line-fill"

  # Resolve the create-object type atom from an explicit `create_object_type` or,
  # failing that, the component's first declared `smart_input_module/0` type.
  defp type_atom(component, create_object_type) do
    cond do
      is_atom(create_object_type) and not is_nil(create_object_type) ->
        create_object_type

      is_binary(create_object_type) and create_object_type != "" ->
        maybe_to_atom(create_object_type)

      is_atom(component) and not is_nil(component) ->
        component
        |> maybe_apply(:smart_input_module, [], fallback_return: [])
        |> List.wrap()
        |> List.first()

      true ->
        nil
    end
  end

  # The module that owns a type's presentation: the component itself if it declares
  # `smart_input_module/0`, otherwise looked up from the registry by type.
  defp type_module(component, type) do
    if is_atom(component) and not is_nil(component) and
         function_exported?(component, :smart_input_module, 0),
       do: component,
       else: component_by_type(type)
  end

  @doc "Iconify name for a smart-input type in the composer's picker (behaviour-driven)."
  def type_icon(component, create_object_type \\ nil) do
    type = type_atom(component, create_object_type)

    (type &&
       maybe_apply(type_module(component, type), :smart_input_icon, [type], fallback_return: nil)) ||
      @default_type_icon
  end

  @doc "Human-readable label for a smart-input type in the composer's picker (behaviour-driven)."
  def type_label(component, create_object_type \\ nil) do
    type = type_atom(component, create_object_type)

    (type &&
       maybe_apply(type_module(component, type), :smart_input_label, [type], fallback_return: nil)) ||
      dynamic_type_label(component)
  end

  defp dynamic_type_label(component) do
    component
    |> maybe_apply(:smart_input_module, [], fallback_return: [])
    |> List.wrap()
    |> List.first()
    |> to_string()
    |> String.capitalize()
  end

  @doc "The types the composer's tray offers: enabled smart input modules other than `base`, unless `smart_input_tray?/0` says no."
  def tray_types(base) do
    Bonfire.UI.Common.SmartInputModule.modules()
    |> Enum.uniq()
    |> Enum.filter(fn module ->
      # not `maybe_apply`: it warns for each module without the callback
      module != base and Bonfire.Common.Extend.module_enabled?(module) and
        (not function_exported?(module, :smart_input_tray?, 0) or
           module.smart_input_tray?() != false)
    end)
  end

  @doc "Like `open_type/3`, back to the base post composer."
  def open_base_type(js \\ %JS{}, opts),
    do: open_type(js, active_smart_input_component(nil, nil), opts)

  def handle_event("toggle_cw", _params, socket) do
    current_opts = e(assigns(socket), :smart_input_opts, %{})
    show_cw = !e(current_opts, :show_cw, false)

    {:noreply,
     socket
     |> assign(smart_input_opts: Map.put(current_opts, :show_cw, show_cw))}
  end

  def handle_event("toggle_sensitive", _params, socket) do
    current_opts = e(assigns(socket), :smart_input_opts, %{})
    show_sensitive = !e(current_opts, :show_sensitive, false)
    new_opts = Map.put(current_opts, :show_sensitive, show_sensitive)

    # off also drops a warning taken from the post replied to, or it would be sent as a plain summary
    new_opts = if show_sensitive, do: new_opts, else: Map.put(new_opts, :show_cw, false)

    {:noreply,
     socket
     |> assign(smart_input_opts: new_opts)
     |> maybe_focus_summary(show_sensitive)}
  end

  # reveals the optional summary field (for types configured with `summary: [enable_toggle: true]`)
  def handle_event("toggle_summary", _params, socket) do
    current_opts = e(assigns(socket), :smart_input_opts, %{})
    show_summary = !e(current_opts, :show_summary, false)

    {:noreply,
     socket
     |> assign(smart_input_opts: Map.put(current_opts, :show_summary, show_summary))
     |> maybe_focus_summary(show_summary)}
  end

  # X on an empty composer: reset the options, never the text, title or destination (the server may not have the last keystrokes yet)
  def handle_event("close_empty", _params, socket) do
    option_defaults = %{
      open: false,
      cw: nil,
      show_cw: false,
      show_sensitive: false,
      show_summary: false,
      create_object_type: nil,
      selected_language: nil
    }

    reset = [
      smart_input_opts: Map.merge(e(assigns(socket), :smart_input_opts, %{}), option_defaults)
    ]

    # the audience too, outside a group or thread
    reset =
      if is_nil(e(assigns(socket), :context_id, nil)) do
        audience = %{
          to_boundaries:
            maybe_apply(Bonfire.Boundaries.Presets, :default_boundaries, [assigns(socket)]),
          to_circles: [],
          exclude_circles: [],
          verb_permissions: %{}
        }

        maybe_send_update(
          Bonfire.UI.Boundaries.CustomizeBoundaryLive,
          "customize_boundary_live",
          audience
        )

        reset ++ Map.to_list(audience)
      else
        reset
      end

    set(socket, reset)

    {:noreply, assign(socket, reset)}
  end

  def handle_event("clear_sensitive", _params, socket) do
    current_opts = e(assigns(socket), :smart_input_opts, %{})

    {:noreply,
     socket
     |> assign(
       smart_input_opts:
         Map.merge(current_opts, %{
           show_sensitive: false,
           show_cw: false,
           show_summary: false,
           cw: nil
         })
     )
     |> Phoenix.LiveView.push_event("smart_input:reset_sensitive", %{})}
  end

  def handle_event(
        "reset_to_default",
        _params,
        %{assigns: %{showing_within: :thread_embed}} = socket
      ) do
    reset_assigns =
      socket
      |> reset_to_default_assigns()
      |> Keyword.put(:reply_to_id, e(assigns(socket), :reply_to_id, nil))
      |> Keyword.put(:context_id, e(assigns(socket), :context_id, nil))

    {:noreply,
     socket
     |> assign(reset_assigns)
     |> clear_draft_status()
     |> Phoenix.LiveView.push_event("smart_input:reset", %{reset_reply_to: false})
     |> Phoenix.LiveView.push_event("smart_input:reset_sensitive", %{})
     |> cancel_all_uploads()}
  end

  def handle_event("reset_to_default", _params, socket) do
    clear_assigns = reset_to_default_assigns(socket)

    set(socket, clear_assigns)

    {:noreply, socket |> assign(clear_assigns) |> do_extra_reset_input()}
  end

  # def handle_event("set", %{"smart_input_as" => smart_input_as}, socket) do
  #   # note: only works with phx-target being the smart input, in other cases use `set/2` instead
  #   {:noreply,
  #    socket
  #    |> assign(smart_input_as: maybe_to_atom(smart_input_as) |> debug("smart_input_as"))}
  # end

  def handle_event("select_smart_input", params, socket) do
    push_event(socket, "mentions-suggestions", %{mentions: e(params, "mentions", [])})

    # Check if we should merge with existing opts
    should_merge = Map.get(params, "merge_opts", false)

    # Parse options from params
    parsed_opts =
      maybe_from_json(e(params, "opts", nil)) || e(assigns(socket), :smart_input_opts, [])

    # `input_status` is server state (set by validate/submit/reset). Buttons push a JSON
    # snapshot of the opts, which would turn `:draft` into "draft" and lose the draft.
    parsed_opts = input_to_atoms(parsed_opts) |> Map.drop([:input_status])

    # Get existing smart_input_opts from socket
    existing_opts = e(assigns(socket), :smart_input_opts, %{})

    # a group's button sends its default audience on every press: keep the one the person chose
    keep_audience? = audience_chosen_here?(parsed_opts, socket)

    parsed_opts =
      if keep_audience?, do: Map.drop(parsed_opts, @audience_keys), else: parsed_opts

    # Only default to open: true if not explicitly set in params
    open_value = if Map.has_key?(parsed_opts, :open), do: parsed_opts.open, else: true

    # Merge opts or use new ones
    opts =
      if should_merge do
        # Merge with existing opts, but new values take precedence
        Map.merge(existing_opts, parsed_opts)
        |> Map.put(:open, open_value)
      else
        # Use new opts directly
        parsed_opts
        |> Enum.into(%{open: open_value})
      end

    to_circles =
      (params["to_circles"] || e(opts, :to_circles, []))
      |> List.wrap()
      |> Enum.flat_map(fn
        {key, val} -> [{key, val}]
        map when is_map(map) -> Enum.map(map, fn {key, val} -> {key, val} end)
        _ -> []
      end)

    # Process exclude_circles (same structure as to_circles)
    exclude_circles =
      (params["exclude_circles"] || e(opts, :exclude_circles, []))
      |> List.wrap()
      |> Enum.flat_map(fn
        {key, val} -> [{key, val}]
        map when is_map(map) -> Enum.map(map, fn {key, val} -> {key, val} end)
        _ -> []
      end)

    # Process to_boundaries - only set if explicitly provided in params or opts
    # Don't use socket fallback here as the component has its own to_boundaries
    # that should be preserved when just minimizing/reopening
    to_boundaries_param = params["to_boundaries"]
    to_boundaries_opt = e(opts, :to_boundaries, nil)

    final_to_boundaries =
      case to_boundaries_param || to_boundaries_opt do
        nil ->
          # No value provided, let the component preserve its existing value
          nil

        [] ->
          # Empty list from params means explicit clear, from opts means preserve
          if to_boundaries_param == [], do: [], else: nil

        value ->
          # JSON round-trip turns tuples like {:clone_context, "name"} into
          # single-key maps %{clone_context: "name"} — convert back to tuples
          # so BoundariesSelectionLive's {id, data} pattern matches.
          List.wrap(value)
          |> Enum.flat_map(
            &Enum.map(List.wrap(&1), fn
              {key, val} -> {key, val}
              %{} = map when map_size(map) == 1 -> Enum.at(map, 0)
              val -> val
            end)
          )
      end

    # NOTE: Do NOT set activity/object/reply_to_id here unless explicitly provided - they are managed by:
    # - reply mechanism (sets them via open_with_text_suggestion -> set)
    # - reset_to_default/remove_data (clears them)
    # This handler runs on the PersistentLive socket which doesn't have those assigns,
    # they're stored in the SmartInputContainerLive component. Setting them to nil here
    # would incorrectly clear them when minimizing/maximizing the composer.

    # Only set reply_to_id if explicitly provided in params or opts
    final_reply_to_id = reply_to_param(params) || reply_to_param(opts)

    # Extract clear_reply_data flag from opts to pass at top level for preserve_reply_state
    clear_reply_data = e(opts, :clear_reply_data, false) || e(params, "clear_reply_data", false)

    resolved_context_id =
      e(opts, :context_id, nil) || e(opts, "context_id", nil) ||
        e(params, "context_id", nil)

    context_group =
      maybe_load_context_group(
        resolved_context_id,
        e(assigns(socket), :context_group, nil),
        final_to_boundaries,
        to_circles,
        e(opts, :mentions, nil) || e(params, "mentions", []),
        current_user(socket)
      )

    selected_component =
      maybe_to_module(e(params, "component", nil) || e(params, "smart_input_component", nil))

    # Priority: an explicit param override, then (when switching via the dropdown) the
    # selected component's own type, then the carried-over opts. The component's type must
    # beat the carried opts — otherwise switching e.g. article→post keeps the stale
    # `create_object_type` (since opts now carries it), leaving article's fields visible.
    resolved_create_object_type =
      e(params, "create_object_type", nil) ||
        (selected_component && primary_smart_input_type(selected_component)) ||
        e(opts, :create_object_type, nil)

    # switching to another type starts from that type's defaults: the person's default boundary (a type with a policy dropdown derives its own default from it, see `SmartInputModule.smart_input_policy/3`) and no policy choice carried over from the previous type
    type_switched? =
      not is_nil(selected_component) and
        to_string(resolved_create_object_type) !=
          to_string(e(existing_opts, :create_object_type, nil))

    opts =
      if type_switched?,
        do: Map.merge(opts, %{type_policy_choice: nil, type_policy_membership: nil}),
        else: opts

    final_to_boundaries =
      if type_switched? and is_nil(final_to_boundaries) and not keep_audience?,
        do: maybe_apply(Bonfire.Boundaries.Presets, :default_boundaries, [assigns(socket)]),
        else: final_to_boundaries

    # store create_object_type INSIDE smart_input_opts too, since the composer
    # templates resolve per-type UI (title/summary/cw/handler) from
    # `@smart_input_opts.create_object_type`
    opts =
      if resolved_create_object_type,
        do: Map.put(opts, :create_object_type, resolved_create_object_type),
        else: opts

    # keep what was typed (see `SmartInputModule`); it stays a draft, `input_status` is untouched
    opts =
      case selected_component && carried_draft_text(socket) do
        text when is_binary(text) -> Map.put(opts, :text, text)
        _ -> opts
      end

    set_assigns =
      [
        smart_input_component: selected_component,
        create_object_type: resolved_create_object_type,
        smart_input_opts: opts,
        showing_within: e(assigns(socket), :showing_within, nil),
        activity_inception: "reply_to",
        mentions: e(opts, :mentions, nil) || e(params, "mentions", []),
        context_group: context_group
      ]
      |> maybe_put(:to_circles, to_circles)
      # opening/minimising (a merge push) keeps the current destination, eg. a reply's
      # thread; explicit clears go through reset_addressing/set, and navigating away
      # clears PersistentLive's context_id
      |> maybe_put(
        :context_id,
        resolved_context_id || (should_merge && e(assigns(socket), :context_id, nil)) || nil
      )
      |> maybe_put(:to_boundaries, final_to_boundaries)
      |> maybe_put(:clear_reply_data, clear_reply_data)
      |> maybe_put(:exclude_circles, exclude_circles)
      |> maybe_put(:reply_to_id, final_reply_to_id)

    # a new destination starts without the previous one's exclusions and per-action permissions, as in reset_addressing/3
    set_assigns =
      if resolved_context_id && resolved_context_id != e(assigns(socket), :context_id, nil),
        do:
          set_assigns
          |> Keyword.put_new(:exclude_circles, [])
          |> Keyword.put(:verb_permissions, %{}),
        else: set_assigns

    # Forward assigns to PersistentLive's SmartInputContainerLive
    set(socket, set_assigns)

    {:noreply,
     socket
     |> assign(opts)
     |> assign(set_assigns)
     |> push_event("focus-editor", %{})}
  end

  # a group, or one of its topics
  def handle_event("select_audience_group", %{"id" => id}, socket) do
    opts = [current_user: current_user(socket), verbs: [:create]]

    with categories when not is_nil(categories) <-
           maybe_module(Bonfire.Classify.Categories, socket),
         {:ok, category} <- categories.get(id, opts),
         {:ok, %{type: :group} = group} <- group_of(categories, category, opts) do
      # within the current group only the place changes: the audience chosen there still holds
      if id(group) == chosen_group_id(e(assigns(socket), :context_group, nil)),
        do: move_within_group(id, socket),
        else: enter_group(id, group, socket)
    else
      _ -> {:noreply, assign_error(socket, l("You cannot post in this group."))}
    end
  end

  def handle_event("select_reply_audience", %{"id" => audience_id}, socket) do
    reply_id = assigns(socket) |> e(:reply_to_id, nil) |> id()
    category_id = e(assigns(socket), :smart_input_opts, :reply_destination, :id, nil)
    category = if category_id, do: %Needle.Pointer{id: category_id}
    current_user = current_user(socket)

    with false <-
           e(assigns(socket), :smart_input_opts, :create_object_type, nil) in [
             :message,
             "message"
           ],
         reply_id when is_binary(reply_id) <- reply_id,
         true <-
           maybe_apply(Bonfire.Boundaries, :can?, [current_user, :reply, reply_id],
             fallback_return: false
           ),
         true <- audience_id in reply_audiences(category, reply_id, current_user) do
      replace_boundary(
        socket,
        audience_id,
        Bonfire.UI.Common.SmartInputLive.reply_audience_label(audience_id)
      )
    else
      _ -> {:noreply, assign_error(socket, l("This audience is not available for this reply."))}
    end
  end

  def handle_event("select_group_audience", %{"id" => audience_id}, socket) do
    with true <- e(assigns(socket), :reply_to_id, nil) in [nil, ""],
         {:ok, category} <-
           maybe_apply(Bonfire.Classify.Categories, :get, [
             e(assigns(socket), :context_id, nil),
             [current_user: current_user(socket), verbs: [:create]]
           ]),
         true <-
           audience_id in maybe_apply(
             Bonfire.Classify.Boundaries,
             :list_post_audiences,
             [category],
             fallback_return: []
           ) do
      label = Bonfire.UI.Common.SmartInputLive.group_audience_label([audience_id], [], %{})

      # also replaces the audience the composer was opened with, which minimising or reopening would put back
      set_smart_input_opts(socket, %{
        to_boundaries: [{audience_id, label}],
        to_circles: [],
        exclude_circles: [],
        audience_chosen_for: chosen_group_id(e(assigns(socket), :context_group, nil))
      })

      replace_boundary(socket, audience_id, label)
    else
      _ -> {:noreply, assign_error(socket, l("This audience is not available in this group."))}
    end
  end

  # a choice in the policy dropdown of the composer's type, or in its boundary modal section: the type's module says what it sets (see `SmartInputModule.smart_input_policy_choose/3`)
  def handle_event("select_type_policy", params, socket) do
    opts = e(assigns(socket), :smart_input_opts, %{})

    with module when not is_nil(module) <- type_policy_module(e(opts, :create_object_type, nil)),
         {:ok, to_boundaries, opts_to_set} <-
           module.smart_input_policy_choose(params, opts, assigns(socket)) do
      set_smart_input_opts(socket, opts_to_set)

      case to_boundaries do
        [{slug, label} | _] -> replace_boundary(socket, to_string(slug), label)
        _ -> {:noreply, socket}
      end
    else
      _ -> {:noreply, assign_error(socket, l("This choice is not available."))}
    end
  end

  def handle_event("select_personal_destination", _params, socket) do
    if e(assigns(socket), :context_group, nil) do
      select_audience_context(
        socket,
        nil,
        nil,
        maybe_apply(Bonfire.Boundaries.Presets, :default_boundaries, [assigns(socket)]),
        []
      )
    else
      {:noreply, socket}
    end
  end

  def handle_event("toggle_audience_circle", %{"id" => circle_id}, socket) do
    circle =
      maybe_apply(
        Bonfire.Boundaries.Circles,
        :list_my_for_sidebar,
        [current_user(socket), [exclude_stereotypes: true]],
        fallback_return: []
      )
      |> Enum.find(&(id(&1) == circle_id))

    # circles are only offered for personal posts (the composer passes "" for "none")
    if circle && e(assigns(socket), :context_id, nil) in [nil, ""] &&
         e(assigns(socket), :reply_to_id, nil) in [nil, ""] do
      circles = e(assigns(socket), :to_circles, [])

      circles =
        if maybe_apply(Bonfire.UI.Boundaries.AudiencePickerLive, :circle_selected?, [
             circles,
             circle_id
           ]),
           do:
             maybe_apply(
               Bonfire.Boundaries.Circles.LiveHandler,
               :remove_from_circle_tuples,
               [[circle_id], circles],
               fallback_return: circles
             ),
           else: circles ++ [{circle_id, "participate"}]

      # Keep an empty selection private too: removing recipients must never broaden access.
      updates = %{to_boundaries: [{"private", l("Private")}], to_circles: circles}

      maybe_send_update(
        Bonfire.UI.Boundaries.CustomizeBoundaryLive,
        "customize_boundary_live",
        updates
      )

      set(socket, updates)
      {:noreply, assign(socket, updates)}
    else
      {:noreply, assign_error(socket, l("This audience is not available."))}
    end
  end

  def handle_event("select_audience", %{"id" => audience_id}, socket) do
    label = personal_audience_label(audience_id, socket)

    cond do
      is_nil(label) ->
        {:noreply, assign_error(socket, l("This audience is not available."))}

      e(assigns(socket), :context_group, nil) ->
        select_audience_context(socket, nil, nil, [{audience_id, label}], [])

      true ->
        replace_boundary(socket, audience_id, label)
    end
  end

  def handle_event("remove_data", _params, socket) do
    # The draft becomes a new profile post visible only to its author; nothing is published.
    socket =
      reset_addressing(
        socket,
        [
          context_id: nil,
          context_group: nil,
          to_boundaries: [{"private", l("Private")}],
          mentions: [],
          # a standalone post, as the confirmation promises (not a reply to the thread root)
          reply_to_id: nil,
          quoted_object: nil,
          quoted_url: nil,
          quoted_boundary: nil
        ],
        context_id: nil,
        mentions: [],
        recipients_editable: false,
        inherit_sensitive: false
      )

    Bonfire.UI.Common.OpenModalLive.close("persistent_modal")
    {:noreply, push_event(socket, "focus-editor", %{})}
  end

  # Turns a draft DM into a regular post: drops the recipients and falls back to the
  # default boundary, keeping the draft text.
  def handle_event("switch_to_post", _params, socket) do
    socket =
      reset_addressing(
        socket,
        [
          smart_input_component: nil,
          create_object_type: nil,
          to_boundaries:
            maybe_apply(Bonfire.Boundaries.Presets, :default_boundaries, [assigns(socket)]),
          mentions: []
        ],
        create_object_type: nil,
        to_circles: [],
        mentions: [],
        recipients_editable: false
      )

    {:noreply, push_event(socket, "focus-editor", %{})}
  end

  # Clears just the quoted post, leaving any other reply state intact.
  def handle_event("remove_quoted", _params, socket) do
    set(socket, quoted_object: nil, quoted_url: nil, quoted_boundary: nil)

    {:noreply, assign(socket, quoted_object: nil, quoted_url: nil, quoted_boundary: nil)}
  end

  def handle_event(action, params, socket)
      when action in [
             "open_boundaries",
             "close_boundaries",
             "select_boundary",
             "remove_boundary",
             "tagify_add",
             "tagify_remove",
             "remove_circle"
           ] do
    maybe_apply(Bonfire.Boundaries.LiveHandler, :handle_event, [action, params, socket])
  end

  # Sent by the browser on reconnect (`phx-auto-recover`): without it the text would come back addressed to everyone.
  def handle_event("recover", params, socket) do
    {:noreply, socket} = handle_event("validate", params, socket)
    socket = recover_sensitive(params, socket)

    # an inline composer gets its reply target from its page, which reconnects too
    if assigns(socket)[:id] == :smart_input,
      do: {:noreply, recover_addressing(params, socket)},
      else: {:noreply, socket}
  end

  # needed for uploads

  def handle_event("validate", params, socket) do
    # Get text from params and text_suggestion from socket.assigns
    text = e(params, "post", "post_content", "html_body", nil)
    body = draft_body(params)

    if is_binary(text) and text != "",
      do:
        Task.start(fn ->
          maybe_apply(Bonfire.Tag.TextContent.Formatter, :prefetch_mentions, [text])
        end)

    # text_suggestion = e(socket.assigns.smart_input_opts, :text_suggestion, "")

    # Check if uploads exist using simplified check
    uploads = e(assigns(socket), :uploads, nil)

    # the owner's status: on a type component's own socket (see `draft_owner/1`) its local copy can be
    # older than what the composer renders down to it
    input_status =
      if draft_owner(socket),
        do: e(assigns(socket), :smart_input_opts, :input_status, nil),
        else: assigns(socket)[:input_status]

    # Any content-bearing field counts, not just the body. `e` treats "" as
    # empty, so these are nil until actually filled in.
    has_content? =
      body not in [nil, ""] or
        not is_nil(e(params, "post", "post_content", "name", nil)) or
        not is_nil(e(params, "post", "post_content", "summary", nil)) or
        not is_nil(e(params, "quoted_url", nil)) or
        has_choice_content?(params)

    has_uploads? = uploads && uploads[:files] && uploads.files.entries != []
    target = List.wrap(params["_target"])

    input_status =
      cond do
        has_content? or has_uploads? ->
          :draft

        # only a change to a content field may revert to disabled — other
        # controls in the same form (e.g. poll toggles) also trigger validate
        match?(["post", "post_content" | _], target) or match?(["choices" | _], target) ->
          nil

        true ->
          input_status
      end
      |> debug("drafting in validation")

    # Update the socket's own smart_input_opts
    # Preserve reset_smart_input if it's already true (don't overwrite after successful post)
    selected_language = e(params, "language", nil)

    socket =
      socket
      |> assign(
        # for switching type; not in `smart_input_opts`, which re-renders every composer part
        composer_draft_text: kept_draft(body, assigns(socket)[:composer_draft_text]),
        reset_smart_input: e(assigns(socket), :reset_smart_input, false),
        input_status: input_status,
        # lets cancel-upload know whether text content remains
        has_draft_content: has_content?,
        smart_input_opts:
          maybe_put(
            e(assigns(socket), :smart_input_opts, %{}),
            :selected_language,
            selected_language
          )
      )

    # ATTEMPTED FIX: Instead of sending a complete new set of assigns that might override
    # context data like activity, we only update the component's smart_input_opts property
    # directly using update_component
    # maybe_update_smart_input_component(
    #   Bonfire.UI.Common.SmartInputContainerLive,
    #   :smart_input,
    #   :smart_input_opts,
    #   fn existing_opts ->
    #     Map.merge(existing_opts, %{input_status: drafting? && :draft})
    #   end
    # )

    {:noreply, send_draft_status(socket)}
  end

  # # Helper function to update a component's property without replacing the entire component state
  # defp maybe_update_smart_input_component(component, id, property, update_fn) do
  #   try do
  #     maybe_send_update(component, id, %{property => update_fn.(%{})})
  #   rescue
  #     _ -> nil
  #   catch
  #     _ -> nil
  #   end
  # end

  # def smart_input_opts(context_or_args) do
  #     cond do
  #       # From direct assigns map
  #       is_map(context_or_args) && Map.has_key?(context_or_args, :smart_input_opts) ->
  #         context_or_args.smart_input_opts

  #       # From socket
  #       is_map(context_or_args) && Map.has_key?(context_or_args, :assigns) ->
  #         e(context_or_args.assigns, :smart_input_opts, %{})

  #       # From context map
  #       _ ->
  #         e(context_or_args, :smart_input_opts, %{})
  #     end
  #   end

  # def should_disable_submit?(context_or_args) do
  #   # Extract smart_input_opts based on the input type
  #   smart_input_opts = smart_input_opts(context_or_args)

  #   if is_map(smart_input_opts) && Map.has_key?(smart_input_opts, :input_status) do
  #     smart_input_opts.input_status != :draft
  #   else
  #     # Default to disabled if we can't determine state
  #     true
  #   end
  # end

  def handle_event("select", params, socket) do
    maybe_apply(Bonfire.Boundaries.LiveHandler, :handle_event, ["select", params, socket],
      fallback_return: {:noreply, socket}
    )
  end

  def handle_event("cancel-upload", %{"ref" => ref}, socket) do
    # Safely cancel upload

    try do
      # Cancel the upload - check if uploads exist first
      socket = Phoenix.LiveView.cancel_upload(socket, :files, ref)

      # tracked by validate once anything is typed; before that, prefilled text
      has_content? =
        case assigns(socket)[:has_draft_content] do
          tracked when is_boolean(tracked) -> tracked
          _ -> not is_nil(e(assigns(socket), :smart_input_opts, :text, nil))
        end

      uploads = e(assigns(socket), :uploads, nil)

      input_status =
        if(has_content? || (uploads && e(uploads, :files, :entries, []) != []), do: :draft)
        |> debug("drafting after cancel-upload")

      socket = assign(socket, reset_smart_input: false, input_status: input_status)

      # Return the updated socket directly
      {:noreply, socket}
    rescue
      e ->
        warn(e, "Error in cancel-upload handler")
        {:noreply, socket}
    catch
      e ->
        warn(e, "Error in cancel-upload handler")
        {:noreply, socket}
    end
  end

  # asked by the emoji picker when it opens, so a page doesn't carry the list
  def handle_event("custom_emojis", _params, socket) do
    # loaded again: the composer outlives page changes, so its own copy of the user misses emojis added in the settings since
    user =
      maybe_apply(
        Bonfire.Me.Users,
        :get_current,
        [current_user_id(socket), current_account_id(socket)],
        fallback_return: nil
      ) || current_user(socket)

    emojis =
      maybe_apply(Bonfire.Files.EmojiUploader, :available, [user], fallback_return: [])

    {:reply, %{custom_emojis: emojis}, socket}
  end

  # The composer's media picker. Its state lives in the composer's `smart_input_opts` (which every composer passes on to `InputControlsLive`), set through `set_smart_input_opts/2`, which the composer merges into its own: these events don't get the composer's current options, so the buttons send what they need (`open`, and the ids already picked).
  def handle_event("toggle-media-picker", params, socket) do
    set_smart_input_opts(socket, %{media_picker_open: params["open"] == "true"})
    {:noreply, socket}
  end

  # a file picked from the author's own media (Insert or Attach in the picker): shown among the uploads, and sent as `upload_metadata[<media id>][media_id]` (see `Bonfire.UI.Common.picked_media/2`)
  def handle_event("pick-media", %{"id" => media_id} = params, socket) do
    set_picked_media(socket, Enum.uniq(picked_ids(socket, params) ++ [media_id]))
  end

  def handle_event("unpick-media", %{"id" => media_id} = params, socket) do
    set_picked_media(socket, picked_ids(socket, params) -- [media_id])
  end

  def handle_event("toggle-cover-image", %{"ref" => ref}, socket) do
    current_cover = e(assigns(socket), :selected_cover, nil)
    # Toggle the cover image - if it's already selected, deselect it, otherwise select it
    new_cover = if current_cover == ref, do: nil, else: ref

    {:noreply, assign(socket, selected_cover: new_cover)}
  end

  def handle_event("reset", _params, socket) do
    {:noreply, reset_input(socket)}
  end

  def handle_event(_, _params, socket) do
    {:noreply,
     socket
     # to avoid un-reset the input
     |> assign(reset_smart_input: false)}
  end

  defp reset_to_default_assigns(socket) do
    [
      reset_smart_input: true,
      # the caller pushes the reset itself (do_extra_reset_input/1, or the thread_embed clause)
      reset_events_pushed: true,
      activity: nil,
      object: nil,
      context_id: nil,
      to_circles: [],
      exclude_circles: [],
      verb_permissions: %{},
      reply_to_id: e(assigns(socket), :thread_id, nil),
      to_boundaries:
        maybe_apply(Bonfire.Boundaries.Presets, :default_boundaries, [assigns(socket)]),
      smart_input_opts:
        default_smart_input_opts(%{create_object_type: nil, recipients_editable: false}),
      clear_reply_data: true
    ]
  end

  def close_smart_input(js \\ %JS{}) do
    js
    |> JS.hide(to: ".smart_input_show_on_open")
    |> JS.push("Bonfire.UI.Common.SmartInput:select_smart_input",
      value: %{
        opts: encode_opts(%{open: false})
      }
    )
  end

  # confirm_close_smart_input is used with modals
  def confirm_close_smart_input(js \\ %JS{}, reusable_modal_id) do
    # First close the modal, then reset the smart input state
    js
    |> JS.push("close",
      target: "##{reusable_modal_id || "modal"}"
    )
    # Reset state after closing modal
    |> close_smart_input()
  end

  def submitting(js \\ %JS{}) do
    js
    |> JS.add_class("!hidden", to: "#main_smart_input_button .toggle_button")
    |> JS.remove_class("!hidden", to: "#main_smart_input_button .submitting_icon")
    |> JS.add_class("btn-disabled", to: "#main_smart_input_button")
    |> JS.set_attribute({"disabled", "true"}, to: "#main_smart_input_button")
  end

  def reset_submitting(js \\ %JS{}, to \\ "#main_smart_input_button") do
    js
    |> JS.remove_class("!hidden", to: "#{to} .toggle_button")
    |> JS.add_class("!hidden", to: "#{to} .submitting_icon")
    |> JS.remove_class("btn-disabled", to: to)
    |> JS.remove_attribute("disabled", to: to)
  end

  def minimize(js \\ %JS{}, opts \\ %{}) do
    js
    # CSS handles the elegant transition animation
    |> JS.add_class("translate-y-100", to: "#smart_input_container")
    # Scroll lock is now handled by the smart_input_container hook via MutationObserver
    # |> JS.show(to: ".smart_input_show_on_minimize")
    |> maybe_push_opts(
      "Bonfire.UI.Common.SmartInput:select_smart_input",
      Map.merge(opts, %{open: false, media_picker_open: false})
    )
  end

  def maximize(js \\ %JS{}) do
    js
    # CSS handles the elegant transition animation
    |> JS.remove_class("translate-y-100", to: "#smart_input_container")
  end

  def inline_expand(js \\ %JS{}, dom_id) do
    js
    |> JS.remove_class("grid-rows-[1fr]", to: "#inline_pill_slot_#{dom_id}")
    |> JS.add_class("grid-rows-[0fr]", to: "#inline_pill_slot_#{dom_id}")
    |> JS.remove_class("grid-rows-[0fr]", to: "#inline_full_slot_#{dom_id}")
    |> JS.add_class("grid-rows-[1fr]", to: "#inline_full_slot_#{dom_id}")
    |> JS.focus_first(to: "#inline_full_#{dom_id} textarea")
  end

  def inline_focus(js \\ %JS{}, dom_id) do
    JS.focus_first(js, to: "#inline_full_#{dom_id} textarea")
  end

  def inline_collapse(js \\ %JS{}, dom_id) do
    js
    |> JS.remove_class("grid-rows-[1fr]", to: "#inline_full_slot_#{dom_id}")
    |> JS.add_class("grid-rows-[0fr]", to: "#inline_full_slot_#{dom_id}")
    |> JS.remove_class("grid-rows-[0fr]", to: "#inline_pill_slot_#{dom_id}")
    |> JS.add_class("grid-rows-[1fr]", to: "#inline_pill_slot_#{dom_id}")
  end

  # A type form that validates on its own component (Surface's `<Form change=…>`, eg. a task or an
  # offer) hands the draft status to the composer that owns it, which passes itself down as `event_target`
  defp send_draft_status(socket) do
    if owner = draft_owner(socket),
      do:
        Phoenix.LiveView.send_update(owner,
          draft_status: Map.take(assigns(socket), [:input_status, :has_draft_content])
        )

    socket
  end

  # the composer that owns the draft, when this socket is another component's (nil on the owner itself)
  defp draft_owner(socket) do
    assigns = assigns(socket)
    myself = assigns[:myself]

    case assigns[:event_target] do
      %Phoenix.LiveComponent.CID{} = owner when owner != myself -> owner
      _ -> nil
    end
  end

  # `choices[N][name]` fields (e.g. poll options) live outside `post[post_content]`
  defp has_choice_content?(params) do
    (e(params, "choices", nil) || %{})
    |> Enum.any?(fn
      {_index, choice} -> not is_nil(e(choice, "name", nil))
      choice when is_map(choice) -> not is_nil(e(choice, "name", nil))
      _ -> false
    end)
  end

  @doc """
  Cancel all pending uploads for the smart input
  This is useful when closing the composer or resetting it
  """
  def cancel_all_uploads(socket) do
    # Only cancel uploads that are not yet completed
    with uploads when not is_nil(uploads) <- e(socket.assigns, :uploads, nil),
         true <- uploads[:files] != nil,
         entries <- uploads.files.entries,
         pending_entries <- Enum.reject(entries, &(&1.done? or &1.cancelled?)) do
      if pending_entries != [] do
        debug("Cancelling #{length(pending_entries)} pending uploads")

        Enum.reduce(pending_entries, socket, fn entry, acc_socket ->
          try do
            Phoenix.LiveView.cancel_upload(acc_socket, :files, entry.ref)
          rescue
            _error -> acc_socket
          catch
            _error -> acc_socket
          end
        end)
      else
        debug("No pending uploads to cancel")
        socket
      end
    else
      _ -> socket
    end
  end

  @doc "The audiences a reply to `reply_to` may choose, falling back to the personal choices when groups are not enabled."
  def reply_audiences(category, reply_to, current_user) do
    maybe_apply(
      Bonfire.Classify.Boundaries,
      :list_reply_audiences,
      [category, reply_to, current_user],
      fallback_return: ["clone_context", "reply_participants"]
    )
  end

  # Preserves draft content, boundaries, and circles: only the context_id moves.
  defp move_within_group(id, socket) do
    if id == e(assigns(socket), :context_id, nil) do
      {:noreply, socket}
    else
      current_opts = e(assigns(socket), :smart_input_opts, %{})

      new_context_group =
        maybe_load_context_group(
          id,
          e(assigns(socket), :context_group, nil),
          e(assigns(socket), :to_boundaries, []),
          e(assigns(socket), :to_circles, []),
          e(current_opts, :mentions, []) || e(current_opts, "mentions", []),
          current_user(socket)
        )

      assigns_to_set = [
        context_id: id,
        context_group: new_context_group,
        smart_input_opts: Map.put(current_opts, :context_id, id)
      ]

      set(socket, assigns_to_set)
      {:noreply, assign(socket, assigns_to_set)}
    end
  end

  defp enter_group(id, group, socket) do
    current_user = current_user(socket)
    group_id = id(group)

    boundaries =
      maybe_apply(Bonfire.Classify.Boundaries, :list_post_audiences, [group], fallback_return: [])
      |> Enum.take(1)

    group_context = load_context_group(group_id, boundaries, [], [group_id], current_user)

    context =
      maybe_load_context_group(id, group_context, boundaries, [], [group_id], current_user)

    select_audience_context(socket, id, context, boundaries, [group_id])
  end

  # posting in a topic takes the permission to post in its group too
  defp group_of(_categories, %{type: :group} = group, _opts), do: {:ok, group}

  defp group_of(categories, %{type: :topic} = topic, opts) do
    case topic |> repo().maybe_preload(:tree) |> e(:tree, :parent_id, nil) do
      nil -> {:error, :not_found}
      parent_id -> categories.get(parent_id, opts)
    end
  end

  defp group_of(_categories, _other, _opts), do: {:error, :not_found}

  defp select_audience_context(socket, context_id, context_group, boundaries, mentions) do
    {:noreply,
     reset_addressing(
       socket,
       [
         context_id: context_id,
         context_group: context_group,
         to_boundaries: boundaries,
         mentions: mentions,
         reply_to_id: nil
       ],
       context_id: context_id,
       mentions: mentions
     )}
  end

  defp replace_boundary(socket, audience_id, label) do
    maybe_apply(
      Bonfire.Boundaries.LiveHandler,
      :handle_event,
      ["replace_boundary", %{"id" => audience_id, "name" => label}, socket],
      fallback_return: {:noreply, socket}
    )
  end

  defp audience_chosen_here?(opts, socket) do
    chosen_for = e(assigns(socket), :smart_input_opts, :audience_chosen_for, nil)
    context_id = e(assigns(socket), :context_id, nil)

    is_binary(chosen_for) and
      chosen_for == chosen_group_id(e(assigns(socket), :context_group, nil)) and
      (e(opts, :context_id, nil) || context_id) == context_id
  end

  # a topic uses its group's audiences, so a choice holds across them
  defp chosen_group_id(context_group),
    do: e(context_group, :group_id, nil) || e(context_group, :id, nil)

  # nil when this person can't pick it
  defp personal_audience_label(audience_id, socket) do
    if audience_id in maybe_apply(Bonfire.Boundaries.Presets, :preset_order, [],
         fallback_return: []
       ) do
      maybe_apply(Bonfire.Boundaries.Presets, :for_preset, [audience_id])
      |> e(:label, audience_id)
    else
      maybe_apply(Bonfire.Boundaries.LiveHandler, :my_acls, [current_user_id(socket)],
        fallback_return: []
      )
      |> Enum.find_value(fn {id, meta} -> if id == audience_id, do: meta.name end)
    end
  end

  # else the warning is hidden, though its text is still in the form, and the post goes out not marked sensitive
  defp recover_sensitive(%{"sensitive" => sensitive}, socket),
    do:
      assign(socket,
        smart_input_opts:
          assigns(socket)
          |> e(:smart_input_opts, %{})
          |> Map.new()
          |> Map.put(:show_sensitive, sensitive == "true")
      )

  defp recover_sensitive(_params, socket), do: socket

  defp recover_addressing(params, socket) do
    recovered =
      with {:ok, destination} <- recover_destination(params, socket),
           {:ok, quoted} <- recover_quote(params, socket) do
        Keyword.merge(destination, quoted)
      else
        _ -> lost_addressing()
      end

    lost? = Bonfire.UI.Common.SmartInputLive.audience_not_chosen?(recovered[:to_boundaries])

    # nothing written: nothing to warn about
    if lost? and assigns(socket)[:input_status] != :draft,
      do: socket,
      else: set_recovered(recovered, lost?, params, socket)
  end

  defp set_recovered(recovered, lost?, params, socket) do
    opts =
      e(assigns(socket), :smart_input_opts, %{})
      # drop what the page opened its composer with (eg. a message), and `cw`, which would replace the typed warning
      |> Map.drop([:cw | @reply_context_keys])
      |> Map.merge(%{create_object_type: nil, recipients_editable: nil})
      |> Map.merge(Map.new(recovered[:smart_input_opts] || []))
      |> Map.put(:open, e(params, "smart_input_opts", "open", nil) == "true")

    updates =
      [reply_to_id: nil, context_id: nil, context_group: nil, mentions: []]
      |> Keyword.merge(recovered)
      |> Keyword.put(:smart_input_opts, opts)
      |> Keyword.put(:clear_reply_data, true)

    set(socket, updates)
    socket = assign(socket, updates)

    if lost?,
      do:
        assign_error(
          socket,
          l("Your text is safe, but who it was for could not be restored. Choose who can see it.")
        ),
      else: socket
  end

  defp recover_destination(params, socket) do
    reply_to_id = e(params, "reply_to", "reply_to_id", nil)
    context_id = e(params, "context_id", nil)

    cond do
      reply_to_id -> recover_reply(reply_to_id, params, socket)
      params["create_object_type"] == "message" -> recover_message(params)
      context_id -> recover_group_post(context_id, params, socket)
      true -> recover_personal_post(params, socket)
    end
  end

  # not `Threads.LiveHandler.reply/4`, which also rewrites the text with its mentions
  defp recover_reply(reply_to_id, params, socket) do
    with {:ok, object} <-
           maybe_apply(Bonfire.Social.Objects, :read, [
             reply_to_id,
             [current_user: current_user(socket)]
           ]),
         reply when is_list(reply) <-
           maybe_apply(Bonfire.Social.Threads.LiveHandler, :prepare_reply_assigns, [
             object,
             e(object, :activity, nil) || %{},
             nil,
             socket
           ]) do
      warning_kept? =
        not is_nil(e(reply, :smart_input_opts, :cw, nil)) and
          not is_nil(e(params, "post", "post_content", "summary", nil))

      # not the parent's `cw` and `show_sensitive`: they would replace what was typed and chosen since
      opts =
        reply[:smart_input_opts]
        |> Keyword.drop([:cw, :show_sensitive])
        |> Keyword.put(:show_cw, warning_kept?)

      to_boundaries =
        if opts[:create_object_type] == :message,
          do: reply[:to_boundaries],
          else:
            chosen_audience(
              params,
              &if(&1 in opts[:reply_audiences],
                do: Bonfire.UI.Common.SmartInputLive.reply_audience_label(&1)
              )
            )

      {:ok,
       reply
       |> Keyword.merge(recovered_recipients(params))
       |> Keyword.merge(to_boundaries: to_boundaries, smart_input_opts: opts)}
    end
  end

  defp recover_message(params) do
    recipients = recovered_recipients(params)

    if recipients[:to_circles] != [],
      do:
        {:ok,
         recipients ++
           [
             to_boundaries: [{"message", l("Message")}],
             create_object_type: :message,
             smart_input_opts: [create_object_type: :message, recipients_editable: false]
           ]}
  end

  defp recover_group_post(context_id, params, socket) do
    user = current_user(socket)
    mentions = List.wrap(params["mentions"])

    with {:ok, category} <-
           maybe_apply(Bonfire.Classify.Categories, :get, [
             context_id,
             [current_user: user, verbs: [:create]]
           ]),
         %{} = context_group <-
           maybe_load_context_group(context_id, nil, nil, [], mentions, user) do
      # the group's page opens the composer with its stored default as is, though publishing may narrow it
      allowed = [group_default_audience(category) | list_post_audiences(category)]

      to_boundaries =
        if params["to_boundaries"] in [nil, []],
          # the group stores no default: publishing works it out
          do: [],
          else:
            chosen_audience(
              params,
              &if(&1 in allowed,
                do: Bonfire.UI.Common.SmartInputLive.group_audience_label([&1], [], %{})
              )
            )

      {:ok,
       recovered_recipients(params) ++
         [
           context_id: context_id,
           context_group: context_group,
           mentions: mentions,
           to_boundaries: to_boundaries,
           smart_input_opts: [
             context_id: context_id,
             mentions: mentions,
             audience_chosen_for: chosen_group_id(context_group)
           ]
         ]}
    end
  end

  defp group_default_audience(category),
    do:
      maybe_apply(Bonfire.Classify.Boundaries, :read_default_content_visibility, [category],
        fallback_return: nil
      )

  defp recover_personal_post(params, socket) do
    defaults =
      maybe_apply(Bonfire.Boundaries.Presets, :default_boundaries, [assigns(socket)],
        fallback_return: []
      )
      |> Map.new()
      # what picking circles sets, see `toggle_audience_circle`
      |> Map.put("private", l("Private"))

    {:ok,
     recovered_recipients(params) ++
       [
         to_boundaries:
           chosen_audience(params, &(defaults[&1] || personal_audience_label(&1, socket)))
       ]}
  end

  defp recover_quote(params, socket) do
    quoted_url = e(params, "quoted_url", nil)
    user = current_user(socket)

    if quoted_url do
      # a form that sends only the url (articles) can't be checked, so its quote isn't restored
      with object_id when is_binary(object_id) <-
             e(params, "smart_input_opts", "quoted_object", nil),
           {:ok, object} <- quoted_object(object_id, user, socket) do
        {:ok,
         quoted_object: object,
         quoted_url: quoted_url,
         quoted_boundary: quoted_boundary(object, user, socket)}
      end
    else
      {:ok, []}
    end
  end

  # `label_if_allowed` answers nil for an audience this person can't choose (any more)
  defp chosen_audience(params, label_if_allowed) do
    chosen = params["to_boundaries"] |> List.wrap() |> Enum.map(&{&1, label_if_allowed.(&1)})

    if chosen != [] and Enum.all?(chosen, fn {_, label} -> label end),
      do: chosen,
      else: Bonfire.UI.Common.SmartInputLive.not_chosen()
  end

  # the form sends exclusions along with the circles, told apart by their `cannot_*` role
  defp recovered_recipients(params) do
    {excluded, included} =
      (params["to_circles"] || [])
      |> Enum.split_with(&match?({_, "cannot_" <> _}, &1))

    [
      to_circles: included,
      exclude_circles: excluded,
      verb_permissions:
        for {verb, permissions} <- params["verb_permissions"] || %{}, into: %{} do
          {maybe_to_atom(verb),
           Map.new(permissions, fn {to, value} -> {to, maybe_to_atom(value)} end)}
        end
    ]
  end

  defp lost_addressing do
    [
      to_boundaries: Bonfire.UI.Common.SmartInputLive.not_chosen(),
      to_circles: [],
      exclude_circles: [],
      verb_permissions: %{}
    ]
  end

  # Keep the editor/upload state; reset only the addressing (circles, exclusions, permissions, reply) that belonged to the previous destination.
  defp reset_addressing(socket, updates, opts_updates) do
    opts =
      e(assigns(socket), :smart_input_opts, %{})
      |> Map.drop(reply_context_keys())
      |> Map.merge(Map.new(opts_updates))
      |> Map.put(:open, true)

    updates =
      [
        to_circles: [],
        exclude_circles: [],
        verb_permissions: %{},
        activity: nil,
        object: nil,
        clear_reply_data: true
      ]
      |> Keyword.merge(updates)
      |> Keyword.put(:smart_input_opts, opts)

    set(socket, updates)
    assign(socket, updates)
  end

  # Load the group and its topics when the composer's context is a group or topic, reusing what is already loaded when moving within the group.
  defp maybe_load_context_group(
         context_id,
         existing_group,
         to_boundaries,
         to_circles,
         mentions,
         user
       )
       when is_binary(context_id) do
    cached_topics = e(existing_group, :topics, [])

    cond do
      e(existing_group, :id, nil) == context_id ->
        existing_group

      # Cached: switching back to the root group from within a topic.
      e(existing_group, :group_id, nil) == context_id ->
        switch_context(existing_group, context_id, e(existing_group, :group_name, ""), :group)

      # Cached: switching to a topic whose siblings were preloaded with the group.
      matching_topic = Enum.find(cached_topics, fn t -> id(t) == context_id end) ->
        switch_context(
          existing_group,
          context_id,
          category_name(matching_topic, l("topic")),
          :topic
        )

      true ->
        load_context_group(context_id, to_boundaries, to_circles, mentions, user)
    end
  end

  defp maybe_load_context_group(_, _, _, _, _, _), do: nil

  defp switch_context(existing_group, id, name, type) do
    Map.merge(existing_group, %{id: id, name: name, type: type})
  end

  defp load_context_group(context_id, to_boundaries, to_circles, mentions, user) do
    case maybe_apply(Bonfire.Classify.Categories, :get, [
           context_id,
           [[:default], current_user: user]
         ]) do
      {:ok, %{type: :group} = group} ->
        name = category_name(group, l("Group"))

        %{
          id: context_id,
          name: name,
          type: :group,
          group_id: context_id,
          group_name: name,
          # for its picture in the "Post in" menu
          group: repo().maybe_preload(group, profile: [:icon]),
          to_boundaries: to_boundaries,
          to_circles: to_circles,
          mentions: mentions,
          audiences: list_post_audiences(group),
          topics: list_subtopics(context_id, user)
        }

      # First visit lands directly on a topic: when the parent group is preloaded
      # we also fetch its sibling topics so the picker still works.
      {:ok, %{type: :topic} = topic} ->
        parent =
          topic
          |> repo().maybe_preload(parent_category: [:settings, :sensitive, profile: [:icon]])
          |> e(:parent_category, nil)

        parent_id = e(parent, :id, nil)

        %{
          id: context_id,
          name: category_name(topic, l("topic")),
          type: :topic,
          group_id: parent_id,
          group_name: parent_id && category_name(parent, l("Group")),
          group: parent,
          to_boundaries: to_boundaries,
          to_circles: to_circles,
          mentions: mentions,
          audiences: list_post_audiences(topic),
          topics: list_subtopics(parent_id, user)
        }

      _ ->
        nil
    end
  end

  # the classify extension is optional: without it a category shows its fallback name and has no audiences
  defp category_name(category, default) do
    maybe_apply(Bonfire.Classify.Web.Preview.CategoryLive, :name, [category, default],
      fallback_return: default
    )
  end

  defp list_post_audiences(category) do
    maybe_apply(Bonfire.Classify.Boundaries, :list_post_audiences, [category],
      fallback_return: []
    )
  end

  # Only the topics the user may post in: one can be stricter than its group. Capped at 50 to keep the picker dropdown manageable for groups with many topics.
  defp list_subtopics(nil, _user), do: []

  defp list_subtopics(parent_id, user) do
    maybe_apply(Bonfire.Classify.Categories, :list_tree, [
      [:default, parent_category: parent_id, type: :topic, tree_max_depth: 1],
      [current_user: user, verbs: [:create], pagination: %{limit: 50}]
    ])
    |> e(:edges, [])
  end

  # defp maybe_push_opts(js, event, opts)

  defp maybe_push_opts(js, event, %{} = opts) when opts != %{} do
    js
    |> JS.push(event,
      value: %{
        opts: do_encode_opts(opts |> debug("push smart_input_opts")),
        # Flag to indicate we want to merge with existing opts
        merge_opts: true
      }
    )
  end

  defp maybe_push_opts(js, _event, opts) do
    warn(opts, "no smart_input_opts")
    js
  end

  defp encode_opts(%{} = opts) when opts != %{}, do: do_encode_opts(opts)

  defp encode_opts(_), do: nil

  # `invite_picks` stay on the server: its entries are tuples (a circle's has three elements, which cannot be encoded)
  defp do_encode_opts(opts), do: Jason.encode!(Map.drop(opts || %{}, [:text, :invite_picks]))

  # the ids picked so far: the composer's own, else those the button sends as a comma-separated `picked` (a picker tile's can be stale, since its feed's rows don't render again after a pick)
  defp picked_ids(socket, params) do
    case e(assigns(socket), :smart_input_opts, :picked_media, nil) do
      [_ | _] = picked -> Enum.map(picked, &e(&1, :id, nil))
      _ -> picked_ids(params)
    end
  end

  defp picked_ids(%{"picked" => picked}) when is_binary(picked),
    do: String.split(picked, ",", trim: true)

  defp picked_ids(_), do: []

  # the author's own `Media` with these ids, in that order (one query), as plain maps (the composer's options are encoded as JSON, which a `Media` struct isn't) with what their preview needs, including how many objects use each already, for the note by its alt text
  defp set_picked_media(socket, ids) do
    picked =
      case ids != [] &&
             maybe_apply(
               Bonfire.Files.Media,
               :many,
               [[id: ids, creator: current_user_id(socket)]],
               fallback_return: nil
             ) do
        {:ok, media} ->
          by_id = Map.new(media, &{&1.id, &1})

          for id <- ids,
              %{} = m <- [by_id[id]],
              do: Bonfire.UI.Common.UploadPreviewsLive.picked_entry(m)

        _ ->
          []
      end

    set_smart_input_opts(socket, %{picked_media: picked})
    {:noreply, socket}
  end

  def set_smart_input_opts(socket, %{} = opts_to_set) do
    # Make sure smart_input_opts is a map
    set_smart_input_opts(
      assigns(socket),
      assigns(socket)[:smart_input_opts] || %{},
      %{} = opts_to_set
    )
  end

  def set_smart_input_opts(context, current_opts, %{} = opts_to_set) do
    # Make sure smart_input_opts is a map
    current_opts = if is_list(current_opts), do: Enum.into(current_opts, %{}), else: current_opts

    # any `cw` sent to `PersistentLive` replaces the typed content warning
    current_opts = Map.delete(current_opts, :cw)

    # Use our consistent merger function
    set(
      context,
      %{smart_input_opts: merge_smart_input_opts(current_opts, opts_to_set)}
    )
  end

  @doc """
  Merges new opts with existing ones, maintaining important state
  Use this helper for consistent merging across functions
  """
  def merge_smart_input_opts(existing_opts, new_opts)
      when is_map(existing_opts) and is_map(new_opts) do
    # Start with existing options
    Map.merge(existing_opts, new_opts)
  end

  @doc """
  Open the composer by setting assigns
  """
  def assign_open(context, assigns_to_set \\ %{}) do
    # Make sure smart_input_opts is a map
    current_opts = assigns_to_set[:smart_input_opts] || %{}
    current_opts = if is_list(current_opts), do: Enum.into(current_opts, %{}), else: current_opts

    # Use our consistent merger function
    set(
      context,
      Enums.merge_as_map(
        assigns_to_set,
        %{smart_input_opts: merge_smart_input_opts(current_opts, %{open: true})}
      )
    )
  end

  # def open_and_reset_if_empty(text, socket_assigns, set_assigns) do
  #   # if empty?(e(socket_assigns, :smart_input_opts, :text, nil) |> debug()), do: replace_input_next_time(socket_assigns)
  #   set(socket_assigns, set_smart_input_text_if_empty: text)
  #   set(socket_assigns[:__context__], set_assigns)
  # end

  @doc """
  Set assigns in the smart input from anywhere in the app (whether using a live component or sticky live view)
  """
  def set(context, assigns) do
    Bonfire.UI.Common.PersistentLive.maybe_send(context, {:smart_input, assigns}) ||
      maybe_send_update(Bonfire.UI.Common.SmartInputContainerLive, :smart_input, assigns)
  end

  @doc """
  Opens the composer on `object_id` as a quote (quoting it, or broadcasting it with `extra_assigns`), previewed below the composer as a card.

  As replying does (`Threads.LiveHandler`): the card's own object and loaded boundary, which the pressed button's component holds, else loaded here, once, as the person. The preview shows it only from a boundary that lets them read it, so `quoted_boundary` goes with it as `reply_to_boundary` goes with a reply.
  """
  def open_quoting(object_id, extra_assigns \\ [], socket) do
    current_user = current_user_required!(socket)

    with {:ok, object} <- quoted_object(object_id, current_user, socket),
         url when is_binary(url) <- Bonfire.Common.URIs.canonical_url(object) do
      open_with_text_suggestion(
        "",
        [
          quoted_object: object,
          quoted_url: url,
          quoted_boundary: quoted_boundary(object, current_user, socket)
        ] ++ extra_assigns,
        socket
      )

      {:ok, object}
    else
      nil -> error(:no_url, "Could not generate URL for this post")
      e -> e
    end
  end

  defp quoted_object(object_id, current_user, socket) do
    case e(assigns(socket), :object, nil) do
      %{id: ^object_id} = object ->
        {:ok, object}

      # `:with_creator` + `:with_content` so the card can render the author and body without a flash. As them, since they're shown it
      _ ->
        Bonfire.Common.Needles.get(object_id,
          current_user: current_user,
          preload: [:with_creator, :with_content]
        )
    end
  end

  defp quoted_boundary(object, current_user, socket) do
    case e(assigns(socket), :object_boundary, nil) do
      %{object_id: _, verbs: verbs} = loaded when is_list(verbs) ->
        loaded

      _ ->
        maybe_apply(Bonfire.Boundaries, :boundaries_on_objects, [[id(object)], current_user],
          fallback_return: %{}
        )
        |> Map.get(id(object))
    end
  end

  def open_with_text_suggestion(text, set_assigns, socket_or_context) do
    # NOTE: Do NOT call replace_input_next_time here - it triggers a reset event that
    # can race with the mention_suggestions event, causing mentions to flash and disappear.
    # The reset_smart_input: false below is sufficient to prevent resetting.

    # Reply and quote are mutually exclusive composer targets. Opening as a reply must
    # drop any pending quote, and quoting must drop any pending reply — otherwise the
    # previous target lingers (preserve_reply_state actively keeps it on nil values).
    set_assigns = enforce_reply_quote_exclusivity(set_assigns)

    # Get current smart_input_opts if available
    current_opts = e(socket_or_context, :assigns, :smart_input_opts, %{})

    set(
      socket_or_context,
      Enums.deep_merge(set_assigns,
        smart_input_opts:
          merge_smart_input_opts(current_opts, %{text_suggestion: text, open: true}),
        reset_smart_input: false
      )
    )
  end

  # If opening the composer as a quote, clear any pending reply target; if opening as a
  # reply, clear any pending quote. `clear_reply_data: true` is required so the container's
  # preserve_reply_state lets the nil values through instead of restoring the old target.
  defp enforce_reply_quote_exclusivity(set_assigns) do
    has_quote =
      not is_nil(assign_value(set_assigns, :quoted_object)) or
        not is_nil(assign_value(set_assigns, :quoted_url))

    has_reply = not is_nil(assign_value(set_assigns, :reply_to_id))

    cond do
      has_quote and not has_reply ->
        put_assigns(set_assigns,
          reply_to_id: nil,
          activity: nil,
          object: nil,
          clear_reply_data: true
        )

      has_reply and not has_quote ->
        put_assigns(set_assigns,
          # a reply starts from its own defaults
          exclude_circles: [],
          verb_permissions: %{},
          quoted_object: nil,
          quoted_url: nil,
          quoted_boundary: nil,
          clear_reply_data: true
        )

      true ->
        set_assigns
    end
  end

  defp assign_value(assigns, key) when is_list(assigns), do: Keyword.get(assigns, key)
  defp assign_value(assigns, key) when is_map(assigns), do: Map.get(assigns, key)
  defp assign_value(_assigns, _key), do: nil

  defp put_assigns(assigns, new) when is_list(assigns), do: Keyword.merge(assigns, new)
  defp put_assigns(assigns, new) when is_map(assigns), do: Map.merge(assigns, Map.new(new))

  def set_smart_input_text(socket_or_context, text \\ "\n") do
    # Get current smart_input_opts if available
    current_opts = e(socket_or_context, :assigns, :smart_input_opts, %{})

    replace_input_next_time(socket_or_context)

    # Merge with existing opts to preserve other properties
    set(
      socket_or_context,
      smart_input_opts: merge_smart_input_opts(current_opts, %{text: text, open: true}),
      reset_smart_input: false
    )

    socket_or_context
  end

  def replace_input_next_time(socket_or_context) do
    set(socket_or_context, reset_smart_input: true)
  end

  def reset_input(%{assigns: %{showing_within: :thread_embed}} = socket) do
    # The embed has no PersistentLive / SmartInputContainerLive to route through,
    # so push the reset event directly. The InlineComposerCollapse hook listens for
    # `phx:smart_input:reset`: it collapses the composer back to its pill and (when
    # replying to a sub-comment) pushes `reset_reply_to` so EmbedCommentsLive teleports
    # the portal back to the thread root.
    socket
    |> clear_draft_status()
    |> Phoenix.LiveView.push_event("smart_input:reset", %{})
    |> Phoenix.LiveView.push_event("smart_input:reset_sensitive", %{})
    |> cancel_all_uploads()
  end

  def reset_input(%{assigns: %{showing_within: :thread}} = socket) do
    # debug("THREad")

    # Send message to update smart input component assigns (side effect)
    set(socket,
      # trigger phx-update="replace" for elements that need resetting
      reset_smart_input: true,
      reset_events_pushed: true,
      activity: nil,
      object: nil,
      quoted_object: nil,
      quoted_url: nil,
      quoted_boundary: nil,
      to_circles: [],
      exclude_circles: [],
      verb_permissions: %{},
      reply_to_id: e(assigns(socket), :thread_id, nil),
      to_boundaries:
        maybe_apply(Bonfire.Boundaries.Presets, :default_boundaries, [assigns(socket)]),
      smart_input_opts: default_smart_input_opts(),
      # Tell preserve_reply_state to allow clearing activity/object/reply_to_id
      clear_reply_data: true
    )

    do_extra_reset_input(socket)
  end

  def reset_input(%{assigns: %{showing_within: :messages}} = socket) do
    # Send message to update smart input component assigns (side effect)
    set(socket,
      # trigger phx-update="replace" for elements that need resetting
      reset_smart_input: true,
      reset_events_pushed: true,
      activity: nil,
      object: nil,
      quoted_object: nil,
      quoted_url: nil,
      quoted_boundary: nil,
      to_circles: [],
      exclude_circles: [],
      verb_permissions: %{},
      smart_input_opts: default_smart_input_opts(),
      # Tell preserve_reply_state to allow clearing activity/object/reply_to_id
      clear_reply_data: true
    )

    do_extra_reset_input(socket)
  end

  def reset_input(socket) do
    # Send message to update smart input component assigns (side effect)
    set(socket,
      # trigger phx-update="replace" for elements that need resetting
      reset_smart_input: true,
      reset_events_pushed: true,
      activity: nil,
      object: nil,
      quoted_object: nil,
      quoted_url: nil,
      quoted_boundary: nil,
      smart_input_component: nil,
      context_id: nil,
      to_circles: [],
      exclude_circles: [],
      verb_permissions: %{},
      reply_to_id: e(assigns(socket), :thread_id, nil),
      thread_id: nil,
      to_boundaries:
        maybe_apply(Bonfire.Boundaries.Presets, :default_boundaries, [assigns(socket)]),
      smart_input_opts: default_smart_input_opts(%{create_object_type: nil}),
      # Tell preserve_reply_state to allow clearing activity/object/reply_to_id
      clear_reply_data: true
    )

    do_extra_reset_input(socket)
  end

  # the server owns the summary field's visibility (a JS class toggle would stick across
  # patches and outlive a server-side hide), so focus is sent once the field is rendered
  defp maybe_focus_summary(socket, true),
    do: Phoenix.LiveView.push_event(socket, "smart_input:focus_summary", %{})

  defp maybe_focus_summary(socket, _), do: socket

  # post editor and poll question, or task and offer description
  defp draft_body(%{"post" => %{"post_content" => %{"html_body" => body}}}) when is_binary(body),
    do: body

  defp draft_body(%{"post" => %{"note" => note}}) when is_binary(note), do: note
  defp draft_body(_), do: nil

  # the poll question flattens a multi-line draft: keep the paragraphs while it's unedited (flattening never lengthens text)
  defp kept_draft(new, previous)
       when is_binary(new) and is_binary(previous) and new != previous and
              byte_size(new) <= byte_size(previous) do
    if new == Bonfire.Common.Text.normalize_whitespace(previous), do: previous, else: new
  end

  defp kept_draft(new, _previous), do: new

  # only while drafting (a reset sets `input_status` to nil); "" too, so cleared text stays cleared
  defp carried_draft_text(socket) do
    if assigns(socket)[:input_status] == :draft,
      do: assigns(socket)[:composer_draft_text]
  end

  defp default_smart_input_opts(extra \\ %{}) do
    Map.merge(
      %{
        open: false,
        text_suggestion: nil,
        text: nil,
        title: nil,
        audience_chosen_for: nil,
        cw: nil,
        show_cw: false,
        show_sensitive: false,
        show_summary: false
      },
      extra
    )
  end

  @doc "After the server refused what the composer sent: keep the composer as it is and give back the dock button that `submitting/1` disabled."
  def refused(socket) do
    push_event(socket, "js-exec-attr-event", %{to: "#main_smart_input_button", attr: "phx-reset"})
  end

  defp do_extra_reset_input(socket) do
    # the reset goes with this reply, so the editor unlocks and clears at once (PersistentLive skips its own: reset_events_pushed)
    socket
    |> clear_draft_status()
    |> push_event("smart_input:reset", %{})
    |> push_event("smart_input:reset_sensitive", %{})
    |> refused()
    |> cancel_all_uploads()
  end

  @doc "Ends the draft on the composer that owns it (`SmartInputContainerLive`, or an inline composer): after a post, a discard, or a reset sent from elsewhere."
  def clear_draft_status(socket), do: assign(socket, input_status: nil, has_draft_content: nil)

  def toggle_expanded(js \\ %JS{}, target, btn, class) when is_binary(class) do
    # TODO: document
    js
    |> JS.toggle(to: target)
    #  seems toggle as in and out classes we could use: https://hexdocs.pm/phoenix_live_view/Phoenix.LiveView.JS.html#toggle/1
    |> toggle_class(btn, class)
  end

  def show_expanded(js \\ %JS{}, target, btn, class) when is_binary(class) do
    # TODO: document
    js
    |> JS.show(to: target)
    #  seems toggle as in and out classes we could use: https://hexdocs.pm/phoenix_live_view/Phoenix.LiveView.JS.html#toggle/1
    |> toggle_class(btn, class)
  end

  def toggle_class(js \\ %JS{}, btn, class) when is_binary(class) do
    # TODO: document
    js
    |> JS.toggle_class(class, to: btn)

    #  seems toggle as in and out classes we could use: https://hexdocs.pm/phoenix_live_view/Phoenix.LiveView.JS.html#toggle/1
    # |> JS.remove_class(
    #   class,
    #   to: btn <> "." <> class
    # )
    # |> JS.add_class(
    #   class,
    #   to: btn <> ":not(." <> class <> ")"
    # )
  end

  def max_length do
    default = 2000

    Settings.declare_and_get(
      [
        category: :posting,
        name: l("Maximum length of text inputs (e.g. posts)"),
        scopes: [:instance],
        access: [read: :edit],
        type: :integer,
        min: 1
      ],
      [Bonfire.UI.Common.SmartInputLive, :max_length],
      # a literal, not `default`, so the registry can read it for the settings page
      2000
    )
    |> Types.maybe_to_integer(default)

    # |> debug()
  end

  def maybe_from_json_string("{" <> _ = json) do
    json
    |> String.replace(~s(\"), ~s("))
    |> maybe_from_json()
  end

  def maybe_from_json_string(_), do: nil

  def maybe_from_json("{" <> _ = json) do
    with {:ok, data} <- Jason.decode(json) do
      data
    else
      e ->
        warn(e)
        nil
    end
  end

  def maybe_from_json(_), do: nil

  def reply_to_param(%{"reply_to" => "{" <> _ = reply_to}) do
    maybe_from_json(reply_to)
  end

  def reply_to_param(%{"reply_to_id" => reply_to_id}) when is_binary(reply_to_id) do
    reply_to_id
  end

  def reply_to_param(%{"reply_to" => reply_to}) when is_binary(reply_to) do
    reply_to
  end

  def reply_to_param(_) do
    nil
  end

  # def set_smart_input_as(context),
  #   do: Settings.get([:ui, :smart_input_as], :non_blocking, context)

  # def as(smart_input_opts) do
  #   # FIXME: in some situations we end up with `[:non_blocking, :non_blocking, :non_blocking]`
  #   case e(smart_input_opts |> debug("smart_input_opts"), :as, nil) do
  #     as when is_atom(as) -> as
  #     as_list when is_list(as_list) -> List.last(as_list)
  #   end || :non_blocking
  # end

  def all_smart_input_components do
    # Bonfire.Common.Config.get([:ui, :smart_input_components],
    #   post: Bonfire.UI.Social.WritePostContentLive
    # )
    components = Bonfire.UI.Common.SmartInputModule.smart_input_modules_types()

    # the map holds what the modules declare, enabled or not (extensions are toggled at runtime): leave out the entries of those disabled now. An entry is either `module => types` or `type => module`
    enabled =
      Bonfire.UI.Common.SmartInputModule.modules()
      |> Enum.filter(&Bonfire.Common.Extend.module_enabled?/1)
      |> MapSet.new()

    Map.filter(components, fn
      {module, types} when is_list(types) -> module in enabled
      {_type, module} -> module in enabled
    end)
  end

  def active_smart_input_components(smart_input_component, create_object_type) do
    # debug(smart_input_component, "smart_input_component")
    # debug(create_object_type, "create_object_type")
    List.wrap(
      smart_input_component ||
        components_by_type(create_object_type) ||
        active_smart_input_component(smart_input_component, create_object_type)
    )
    |> debug("components")
  end

  def active_smart_input_component(smart_input_component, create_object_type) do
    (smart_input_component ||
       component_by_type(create_object_type) ||
       Bonfire.Common.Config.get([:ui, :default_smart_input]) ||
       Bonfire.UI.Social.WritePostContentLive)
    |> debug("active component")
  end

  # The primary create-object type a composer module declares (the first entry of
  # its `smart_input_module/0`), used to set `create_object_type` when a composer is
  # selected so its hidden form field + per-type UI/routing resolve correctly.
  defp primary_smart_input_type(module) when is_atom(module) and not is_nil(module) do
    module
    |> maybe_apply(:smart_input_module, [], fallback_return: [])
    |> List.wrap()
    |> List.first()
  end

  defp primary_smart_input_type(_), do: nil

  defp component_by_type(create_object_type) when is_atom(create_object_type) do
    e(all_smart_input_components(), create_object_type, nil)
  end

  # a type that went through JSON or a form arrives as text, eg. "event"; `maybe_to_atom/1` leaves text with no matching atom as it is, so this cannot loop
  defp component_by_type(create_object_type)
       when is_binary(create_object_type) and create_object_type != "" do
    case maybe_to_atom(create_object_type) do
      type when is_atom(type) -> component_by_type(type)
      _ -> nil
    end
  end

  defp component_by_type(_) do
    nil
  end

  @doc "The module of a create-object type that declares a policy dropdown (`SmartInputModule.smart_input_policy/3`), or nil."
  def type_policy_module(type) do
    type = if is_binary(type) and type != "", do: maybe_to_atom(type), else: type

    with module when is_atom(module) and not is_nil(module) <- component_by_type(type),
         true <-
           Code.ensure_loaded?(module) and function_exported?(module, :smart_input_policy, 3) do
      module
    else
      _ -> nil
    end
  end

  defp components_by_type(create_object_types) when is_list(create_object_types) do
    Enum.map(create_object_types, &component_by_type/1)
  end

  defp components_by_type(create_object_type) do
    component_by_type(create_object_type)
  end

  # Disabled: it expected `all_smart_input_components/0` to be a keyword list of `type: component` and raised on the map it is now (both directions: `type => module`, `schema => module`, `module => types`), with `Keyword.filter/2` failing on it. It had no callers in any extension, fork, template or test when this was replaced.
  # def smart_input_name(component) do
  #   all_smart_input_components()
  #   |> Keyword.filter(fn {_key, val} -> val == component end)
  #   |> Keyword.keys()
  #   |> List.first()
  #   |> display_name()
  # end

  # A component is named by the first type it declares, provided it is among the components in use (declared, and its extension enabled)
  def smart_input_name(component) do
    name =
      if Map.has_key?(all_smart_input_components(), component),
        do: primary_smart_input_type(component)

    display_name(name)
  end

  defp display_name(name) do
    maybe_to_string(name)
  end

  def activity_type_or_reply(assigns) do
    if e(assigns, :reply_to_id, "") != "" or e(assigns, :thread_id, "") != "",
      do: "reply",
      else: e(assigns, :create_object_type, "post")
  end

  # def boundary_ids(boundary_preset, to_boundaries, create_object_type) do
  #   if is_list(to_boundaries) and length(to_boundaries)>0 do
  #     Enum.map_join(to_boundaries, "\", \"", &elem(&1, 1))
  #   else
  #     if create_object_type in [:message, "message"],
  #       do: "message",
  #       else: boundary_preset || "public"
  #   end
  # end

  # def boundary_names(boundary_preset, to_boundaries, create_object_type) do
  #   if is_list(to_boundaries) and length(to_boundaries)>0 do
  #     Enum.map_join(to_boundaries, "\", \"", &elem(&1, 0))
  #   else
  #     if create_object_type in [:message, "message"],
  #       do: "Message",
  #       else: boundary_preset || "Public"
  #   end
  # end
end
