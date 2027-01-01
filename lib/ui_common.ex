defmodule Bonfire.UI.Common do
  @moduledoc "./README.md" |> File.stream!() |> Enum.drop(1) |> Enum.join()

  use Bonfire.Common.Utils
  use Untangle
  alias Bonfire.Common.PubSub
  alias Bonfire.UI.Common.ErrorHandling
  alias Phoenix.LiveView.JS

  declare_extension(l("Common UI components"),
    icon: "fluent-mdl2:web-components",
    emoji: "🧩",
    description: l("Reusable user interface components and utilities.")
  )

  defmacro __using__(_opts) do
    # TODO: pass opts to the nested `use`
    quote do
      use Bonfire.Common.Utils
      use Untangle
      import Bonfire.UI.Common
      import Bonfire.UI.Common.Modularity.DeclareHelpers
      alias Bonfire.Common.PubSub
      alias Phoenix.LiveView.JS
    end
  end

  # a row of the Safety page, declared beside its reader
  Bonfire.Common.Settings.declare_key([:ui, :show_activity_counts],
    category: :safety_wellbeing,
    order: 6,
    name: l("Show metrics (likes, boosts, followers, posts)"),
    description:
      l(
        "Display reaction counts, follower counts, and post counts on profiles and activities (may not be accurate for federated content)"
      ),
    scopes: [:user, :instance],
    type: :boolean,
    default: false,
    badge: [value: true, label: l("Vanity Metrics")]
  )

  @doc """
  Whether to display activity counts (likes/boosts/replies) in the UI.

  Pass a pre-resolved boolean as `override` (e.g. assigned once per batch by an `update_many` preload) to skip the per-render settings lookup; `nil` falls back to reading the `[:ui, :show_activity_counts]` setting from the context.
  """
  def show_activity_counts?(override \\ nil, context)

  def show_activity_counts?(nil, context),
    do: !!Bonfire.Common.Settings.get([:ui, :show_activity_counts], false, context)

  def show_activity_counts?(override, _context), do: !!override

  @doc """
  Whether the request's `Accept` header includes the given media type, for content negotiation at LiveView mount time (e.g. serving the markdown or RSS variant of a browser page).

  Reads the copy of the header that `save_accept_header/2` (see `Bonfire.UI.Common.EndpointTemplate`) puts in the session, so it takes the LiveView `session` map rather than a conn.

  ## Examples

      iex> http_accepts?(%{"accept_header" => "text/markdown"}, "text/markdown")
      true

      iex> http_accepts?(%{"accept_header" => "text/html,application/xhtml+xml;q=0.9"}, "text/markdown")
      false

      iex> http_accepts?(%{}, "text/markdown")
      false
  """
  def http_accepts?(session, media_type) when is_map(session) and is_binary(media_type) do
    case Map.get(session, "accept_header") do
      accept_header when is_binary(accept_header) ->
        String.contains?(accept_header, media_type)

      _ ->
        false
    end
  end

  def maybe_component(module, context \\ []) do
    import Bonfire.UI.Common.Timing

    time_section_accumulate :maybe_component do
      case maybe_module(module, context) do
        nil ->
          warn(module, "Component module is disabled and no replacement was configured")
          Bonfire.UI.Common.DisabledModuleLive

        module ->
          module
      end
    end
  end

  def maybe_apply_or_ret(assigns, mod, fun) when is_atom(fun) and not is_nil(fun),
    do:
      maybe_apply(mod, fun, [assigns], fn error, _details ->
        error(error)
        assigns
      end)

  def maybe_apply_or_ret(assigns, _, _), do: assigns

  @doc """
  Renders a function component chosen at runtime — the plain-LiveView replacement for Surface's `<StatelessComponent module={...}>` (see the docs' [dynamic component rendering](https://hexdocs.pm/phoenix_live_view/Phoenix.Component.html#module-dynamic-component-rendering)pattern). `module` is applied as a function component (its `render/1`, or
  `@function`) with the remaining assigns and slots forwarded. Pair it with `maybe_component/2` at the call site, which resolves a disabled module to `DisabledModuleLive` rather than nil, so `module` is always renderable:

      <.dynamic_component module={maybe_component(Some.Live, @__context__)} foo={@bar} />

  A stateful `<StatefulComponent>` maps instead to Phoenix's own
  `<.live_component module={...}>`, which takes a dynamic module natively.
  """
  def dynamic_component(%{module: _mod} = assigns) do
    {mod, assigns} = Map.pop(assigns, :module)
    {fun, assigns} = Map.pop(assigns, :function, :render)
    maybe_apply_or_ret(assigns, mod, fun)
  end

  @doc """
  Classifies a component module:

    * still-Surface module → its own `component_type/0`
      (`Surface.Component` or `Surface.LiveComponent`)
    * else, LiveView's `__live__/0` present → `Phoenix.LiveComponent`
    * else → `Phoenix.Component`

  Order matters: Surface live components ALSO export `__live__/0`, so check Surface's `component_type/0` first.
  """
  def component_type(module) when is_atom(module) and not is_nil(module) do
    cond do
      function_exported?(module, :component_type, 0) -> module.component_type()
      function_exported?(module, :__live__, 0) -> Phoenix.LiveComponent
      true -> Phoenix.Component
    end
  end

  def component_type(_), do: Phoenix.Component

  @doc """
  Whether a component module is a live (stateful) one, rendered with an id: a `Surface.LiveComponent` or a `Phoenix.LiveComponent`, as `component_type/1` classifies it.

  Limits: a module that isn't loaded is loaded first, and one that can't be (it doesn't exist) is not stateful, as is `nil`. A module that is no component at all is not stateful either, since `component_type/1` takes it for a `Phoenix.Component`.
  """
  def stateful_component?(module) when is_atom(module) and not is_nil(module),
    do:
      Code.ensure_loaded?(module) and
        component_type(module) in [Surface.LiveComponent, Phoenix.LiveComponent]

  def stateful_component?(_), do: false

  # defmacro render_sface_or_native(opts \\ []) do
  #   if extension_enabled?(:live_view_native) and Version.match?(System.version(), ">= 1.15.0") do
  #     quote do
  #       def render(%{format: :html} = assigns) do
  #         assigns
  #         |> maybe_apply_or_ret(__MODULE__, unquote(opts)[:prepare_assigns_fn])
  #         |> render_sface()
  #       end

  #       # def render(%{format: _} = assigns) do
  #       #   assigns
  #       #   |> maybe_apply_or_ret(__MODULE__, unquote(opts)[:prepare_assigns_fn])
  #       #   |> render_native() # FIXME
  #       # end

  #       def render(assigns) do
  #         assigns
  #         |> maybe_apply_or_ret(__MODULE__, unquote(opts)[:prepare_assigns_fn])
  #         |> render_sface()
  #       end
  #     end
  #   else
  #     # fallback to only HTML for backwards compat with older Elixir versions
  #     quote do
  #       def render(assigns) do
  #         assigns
  #         |> maybe_apply_or_ret(__MODULE__, unquote(opts)[:prepare_assigns_fn])
  #         |> render_sface()
  #       end
  #     end
  #   end
  # end

  @doc """
  Renders a HEEx template inline in a controller.

  ## Example

      use Bonfire.UI.Common.Web, :controller
      use Phoenix.Component

      def index(conn, _) do
        render_inline conn, ~H"<u><%= @current_user.name %></u>"
      end
  """
  defmacro render_inline(conn, template) do
    quote do
      %Plug.Conn{assigns: var!(assigns)} = conn = unquote(conn)
      html(conn, Phoenix.HTML.Safe.to_iodata(unquote(template)))
    end
  end

  @doc """
  Special LiveView helper function which allows loading LiveComponents in regular Phoenix views: `live_render_component(@conn, MyLiveComponent)`

  TODO: deduplicate if same as `render_inline`
  """
  def live_render_component(conn, load_live_component) do
    if module_enabled?(load_live_component),
      do:
        Phoenix.LiveView.Controller.live_render(
          conn,
          Bonfire.UI.Common.StatefulComponentView,
          session: %{
            "load_live_component" => load_live_component
          }
        )
  end

  def live_render_with_conn(conn, live_view) do
    Phoenix.LiveView.Controller.live_render(conn, live_view, session: %{"conn" => conn})
  end

  # # WIP
  # defmacro live_view_for_component(component_module, plugs \\ [Bonfire.UI.Me.LivePlugs.LoadCurrentUser], attrs \\ []) do
  #   view_module = Module.concat(Macro.expand(component_module, __CALLER__), PageLive)

  #   quote do
  #     defmodule unquote(view_module) do
  #       use Bonfire.UI.Common.Web, :surface_live_view

  #       # Load the list of plugs with on_mount
  #       on_mount {Bonfire.UI.Common.LivePlugs, unquote(plugs)}

  #       def render(assigns) do
  #         component_module = unquote(component_module)
  #         live_component(unquote(attrs) |> Enum.into(%{module: component_module, id: component_module}))

  #         # assigns = assigns
  #         # |> assign(
  #         #   component_module: unquote(component_module),
  #         #   attrs:
  #         # )

  #         # quote_surface do
  #         #   ~F"""
  #         #   <StatefulComponent
  #         #     id={@component_module}
  #         #     module={maybe_component(@component_module, @__context__)}
  #         #     {...@attrs}
  #         #   />
  #         #   """
  #         # end
  #       end
  #     end

  #     # Return the view module name
  #     unquote(view_module)
  #   end
  # end

  def assign_generic(socket_or_conn, {:error, error}) do
    assign_error(socket_or_conn, error)
  end

  def assign_generic(%Phoenix.LiveView.Socket{} = socket, assigns) do
    Phoenix.Component.assign(socket, assigns)
  end

  def assign_generic(%Plug.Conn{} = conn, assigns) do
    Plug.Conn.merge_assigns(conn, maybe_to_keyword_list(assigns, false))
  end

  def assign_generic(%{} = map, assigns) do
    Map.merge(map, Map.new(assigns))
  end

  def assign_generic({:ok, something}, assigns) do
    assign_generic(something, assigns)
  end

  def assign_generic(other, assigns) do
    warn(other, "Expected a Socket or Conn, got")
    Map.new(assigns)
  end

  def assign_generic(%Phoenix.LiveView.Socket{} = socket, key, value) do
    Phoenix.Component.assign(socket, key, value)
  end

  def assign_generic(%Plug.Conn{} = conn, key, value) do
    Plug.Conn.assign(conn, key, value)
  end

  def assign_generic(%{} = map, key, value) do
    Map.put(map, key, value)
  end

  def assign_generic(_, key, value) do
    %{} |> Map.put(key, value)
  end

  # context writes now go through SurfContext (behavior-identical merge into the :__context__ assign; Surface's compiler threads the ASSIGN value regardless of writer, so this is safe while Surface components remain), this was the single Surface.Components.Context coupling point in app code
  defp put_context(%Plug.Conn{} = conn, assigns) do
    SurfContext.put(conn, assigns)
  end

  defp put_context(%{} = socket_or_assigns, assigns) do
    SurfContext.put(socket_or_assigns, assigns)
  end

  def assign_global(socket, assigns) when is_map(assigns) do
    # need this so any non-atom keys are turned into atoms
    Enums.input_to_atoms(assigns,
      discard_unknown_keys: true,
      values: false,
      also_discard_unknown_nested_keys: false
    )
    |> Keyword.new()
    |> assign_global(socket, ...)
  end

  def assign_global(
        %{view: view, assigns: %{live_handler_via_module: component_or_view}} = socket,
        assigns
      )
      when is_list(assigns) and view != component_or_view do
    debug(
      component_or_view,
      "since we're assigning globally via a stateful component, send the assigns to parent view"
    )

    send_self_global(socket, assigns)
  end

  def assign_global(socket, assigns) when is_list(assigns) do
    socket
    # also put in non-context assigns
    |> assign_generic(assigns)
    |> put_context(assigns)

    # |> debug("put in context")
  end

  def assign_global(socket, {key, value}), do: assign_global(socket, [{key, value}])

  def assign_global(socket, key, ""), do: assign_global(socket, key, nil)

  def assign_global(socket, key, value) when is_atom(key),
    do: assign_global(socket, [{key, value}])

  def assign_global(socket, key, value) when is_binary(key) do
    case maybe_to_atom(key) do
      key when is_atom(key) ->
        assign_global(socket, [{key, value}])

      _ ->
        warn(key, "Could not assign (key is not an existing atom)")
        socket
    end
  end

  # def assign_global(socket, assign, value) do
  #   socket
  #   |> assign_generic(assign, value)
  #   |> assign_generic(:global_assigns, [assign] ++ Map.get(assigns(socket), :global_assigns, []))
  # end

  # TODO: get rid of assigning everything to a component, and then we'll no longer need this
  # def assigns_clean(%{} = assigns) when is_map(assigns), do: assigns_clean(Map.to_list(assigns))
  def assigns_clean({_, _} = tuple), do: assigns_clean([tuple])

  def assigns_clean(assigns) do
    # ++ [{:current_user, current_user(assigns)}]

    # temp workaround
    # |> IO.inspect
    Enum.reject(assigns, fn
      {key, _}
      when key in [
             :id,
             :flash,
             :__changed__,
             :__surface__,
             # :__context__,
             #  :uploads,
             :socket,
             :myself
           ] ->
        true

      _ ->
        false
    end)

    # |> debug()
  end

  def assigns_minimal(%{} = assigns) when is_map(assigns),
    do: assigns_minimal(Map.to_list(assigns))

  def assigns_minimal(assigns) do
    preserve_global_assigns = Keyword.get(assigns, :global_assigns, []) || []

    # |> debug()
    Enum.reject(assigns, fn
      {:current_user, _} -> false
      {:current_account, _} -> false
      {:global_assigns, _} -> false
      {assign, _} -> assign not in preserve_global_assigns
      _ -> true
    end)

    # |> debug()
  end

  @decorate time()
  def assigns_merge(socket, assigns, new)

  def assigns_merge(%Phoenix.LiveView.Socket{} = socket, assigns, new)
      when is_map(assigns) or is_list(assigns),
      do: assign_generic(socket, assigns_merge(assigns, new))

  def assigns_merge(assigns, new) when is_map(assigns),
    do: assigns_merge(Map.to_list(assigns), new)

  def assigns_merge(assigns, new) when is_map(new),
    do: assigns_merge(assigns, Map.to_list(new))

  def assigns_merge(assigns, new) when is_list(assigns) and is_list(new) do
    assigns
    |> assigns_clean()
    |> deep_merge(new)

    # |> debug()
  end

  def maybe_assign(socket, key, value)
      when is_atom(key) and not is_nil(value) and value != "" do
    assign_generic(socket, key, value)
  end

  def maybe_assign(socket, key, value)
      when is_binary(key) and key != "" and not is_nil(value) and value != "" do
    maybe_assign(socket, maybe_to_atom!(key), value)
  end

  def maybe_assign(socket, _key, _) do
    socket
  end

  @doc "What a disabled action button says, given why `Bonfire.Boundaries.interaction_refusal/4` refused it: federation when that's why, else the button's own `otherwise`."
  def refusal_text(:federation, _otherwise),
    do:
      l("Federation can't reach the author: it may be off, paused, or limited to other instances")

  def refusal_text(_refusal, otherwise), do: otherwise

  @doc "Like `rich/2`, for text that was not sanitised when stored (e.g. fields of remote objects kept as received): strings are sanitised first, or escaped when no sanitiser is available, so they never come out as raw HTML."
  def rich_untrusted(content, opts \\ [])

  def rich_untrusted(content, opts) when is_binary(content) do
    if Bonfire.Common.Extend.module_enabled?(Bonfire.Common.Text.SanitizeHTML),
      do: content |> Text.maybe_sane_html() |> rich(opts),
      else: content |> Text.escape_html() |> rich(opts)
  end

  def rich_untrusted(content, opts), do: rich(content, opts)

  # The input of `rich/2` must already be sanitised HTML or markdown as stored: a string starting with `<` is output as HTML without being sanitised again. Use `rich_untrusted/2` for data that was not sanitised at storage.
  # @decorate time_tree(10)
  def rich(content, opts \\ []) do
    {skip_markdown?, opts} = Keyword.pop(opts, :skip_markdown, false)

    case content do
      _ when is_binary(content) ->
        if skip_markdown? do
          content
        else
          # debug("use MD")

          content
          |> debug("to convert to markdown")
          |> Text.maybe_markdown_to_html([link_rel: nil] ++ opts)
        end
        |> debug("rich content")
        # transform links for local render: LiveView navigation + nofollow on external
        |> Text.prepare_links_for_local_render()
        # for use in views
        |> Phoenix.HTML.raw()

      {:ok, msg} when is_binary(msg) ->
        msg

      {:ok, _} ->
        debug(content)
        l("Ok")

      {:error, msg} when is_binary(msg) ->
        error(msg)
        msg

      {:error, _} ->
        error(content)
        l("Error")

      _ when is_map(content) ->
        error(content, "Unexpected data")
        l("Unexpected data")

      _ when is_nil(content) or content == "" ->
        nil

      %Ecto.Association.NotLoaded{} ->
        nil

      _ ->
        inspect(content)
    end
  end

  def markdown(content) when is_binary(content) do
    content
    # |> Text.maybe_markdown_to_html()
    |> rich()
  end

  def markdown(content) do
    rich(content)
  end

  # TODO: only render this once
  def templated(content, data \\ %{})

  def templated(content, data) when is_binary(content) and content != "" do
    content
    |> Text.maybe_render_templated(data)
    |> debug(content)
    |> Text.maybe_markdown_to_html()
    |> debug()
    |> rich()
  end

  def templated(content, _data) do
    rich(content)
  end

  def templated_or_remote_markdown(content, data \\ nil)

  def templated_or_remote_markdown("http" <> _ = content, data) do
    content = to_string(content)
    # debug(content)

    if Bonfire.Common.URIs.valid_url?(content) do
      with body when is_binary(body) <-
             Bonfire.Common.HTTP.get_cached_body(content) do
        templated(body, data)
      else
        e ->
          debug(e, "Could not fetch remote content")
          templated(content, data)
      end
    else
      templated(content, data)
    end
  end

  def templated_or_remote_markdown(content, data) do
    templated(content, data)
  end

  def current_url(socket_or_assigns, default \\ nil, recursing \\ false) do
    case socket_or_assigns do
      %{current_url: url} when is_binary(url) ->
        url

      %{context: context} = _api_opts ->
        current_url(context, default, true)

      %{__context__: context} = _assigns ->
        current_url(context, default, true)

      %{assigns: assigns} = _socket ->
        current_url(assigns, default, true)

      %{socket: socket} = _socket ->
        current_url(socket, default, true)

      url when is_binary(url) ->
        url

      options when is_list(options) ->
        current_url(Map.new(options), default, true)

      _ ->
        nil
    end ||
      if(recursing == false,
        do:
          (
            debug(socket_or_assigns, "No current_url found in")
            default
          )
      )
  end

  @doc """
  The object this socket holds, when it is the one an event names by `id`, else the `id`. Looked for at each of `paths` in the assigns, in order (by default only `object`), eg. `[[:object], [:activity, :object]]` for a component holding an activity.

  An event carries only an id. When it reaches the component that renders the button, that component's `object` is the one meant, already loaded; when it reaches the page's LiveView, the page's `object` may be something else on the same page (a Follow button for someone taking part in a thread, on the thread's page), so it's used only when the ids match.
  """
  def assigned_object_or_id(socket, id, paths \\ [[:object]]) do
    assigns = assigns(socket)

    (is_binary(id) &&
       Enum.find_value(paths, fn path ->
         object = get_in(assigns, Enum.map(path, &Access.key(&1, nil)))
         if Enums.id(object) == id, do: object
       end)) || id
  end

  def current_user_or_remote_interaction(socket, verb, object) do
    case current_user(socket) do
      %{id: _} = current_user ->
        {:ok, current_user}

      _ ->
        case remote_interaction_url(
               verb,
               e(object, :post_content, :name, nil) || e(object, :name, nil),
               object,
               socket
             ) do
          url when is_binary(url) -> redirect_to(socket, url)
          _ -> redirect_to(socket, "/login")
        end
    end
  end

  @doc """
  Builds the local `/remote_interaction` URL for an object or an id.

  Given the object, loaded with its locality, it puts the object's address in the link, or returns `nil` when another server couldn't reach it or no address can be worked out, so the caller falls back to signing in here (an empty address dead-ends on the remote server). Given only an id, it links with the id, and the remote interaction page looks the object up when opened and decides there.
  """
  # a caller holding only an id gets a link with the id, and the remote interaction page looks it up when opened, instead of every page that shows the link looking it up whether anyone clicks or not. Whether another server can reach it is decided there too
  def remote_interaction_url(verb, name, id, opts) when is_binary(id) do
    maybe_apply(
      Bonfire.UI.Me.RemoteInteractionLive,
      :generate_url_by_id,
      [verb, name, id, to_options(opts)],
      fallback_return: nil
    )
  end

  def remote_interaction_url(verb, name, object, opts) do
    opts = to_options(opts)

    # `canonical_url` needs the object's locality (`:peered`, or `character: [:peered]`), loaded by the caller with the object
    # a local character that doesn't federate cannot be interacted with from another server, so callers fall back to signing in here
    with true <-
           maybe_apply(
             Bonfire.Federate.ActivityPub.AdapterUtils,
             :remotely_reachable?,
             [object],
             fallback_return: false
           ),
         # the socket's assigns or the context, as options: what `canonical_url` reads from them is up to the caller
         object_url when is_binary(object_url) and object_url != "" <-
           canonical_url(object, opts) do
      maybe_apply(
        Bonfire.UI.Me.RemoteInteractionLive,
        :generate_url,
        [verb, name, object_url, opts],
        fallback_return: nil
      )
    else
      _ -> nil
    end
  end

  @doc """
  Where to send a logged-out visitor who tries to `verb` an object.

  Only user profiles have an `/interact/:type` deeplink (the `/@:username/:tab/:extra` route,
  handled in `Bonfire.UI.Me.ProfileLive`), which renders the remote-interaction form in the
  context of the profile being acted on. No other object type has such a route, so appending
  `/interact/<verb>` to eg. a post's path 404s — those go to the standalone
  `/remote_interaction` page instead, falling back to local login when no canonical URL can be
  resolved for the object.
  """
  def guest_interaction_url(verb, name, object, socket_or_ctx) do
    if Types.object_type(object) == Bonfire.Data.Identity.User do
      "#{path(object)}/interact/#{verb}"
    else
      remote_interaction_url(verb, name, object, socket_or_ctx) || "/login"
    end
  end

  # defdelegate content(conn, name, type, opts \\ [do: ""]), to: Bonfire.PublisherThesis.ContentAreas

  def maybe_send_update(component, id, assigns, opts \\ [])

  def maybe_send_update(_component, _id, {:error, error}, opts) do
    assign_error(nil, error, opts[:pid])
  end

  def maybe_send_update(component, id, assigns, pid) when is_pid(pid) do
    maybe_send_update(component, id, assigns, pid: pid)
  end

  def maybe_send_update(component, ids, assigns, opts) when is_list(ids) do
    assigns =
      assigns_clean(assigns)
      |> debug("Try sending to #{component} with ids: #{inspect(ids)}")

    for id <- ids do
      do_send_update(opts[:pid], component, id, assigns)
    end
  end

  def maybe_send_update(component, id, assigns, opts)
      when is_atom(component) and not is_nil(id) do
    debug(assigns, "Try sending to #{component} with id: #{id}")

    do_send_update(
      opts[:pid],
      component,
      id,
      assigns_clean(assigns)
    )
  end

  def maybe_send_update(component, id, _assigns, _opts)
      when not is_nil(id) do
    error(component, "expected a component module but got")
  end

  def maybe_send_update(_component, id, _assigns, _) do
    error(id, "expected a component ID but got")
  end

  defp do_send_update(pid, component, id, assigns)
       when is_atom(component) and not is_nil(id) do
    # Phoenix.LiveView.Channel.ping(self())

    # GenServer.call(Phoenix.LiveView.Channel, :ping)
    # |> debug()
    # :sys.get_state(pid)

    Phoenix.LiveView.send_update(
      pid || self(),
      component,
      Enum.into(assigns, %{id: id})
    )
  end

  def assigns_subscribe(%Phoenix.LiveView.Socket{} = socket, assign_names)
      when is_list(assign_names) or is_atom(assign_names) or
             is_binary(assign_names) do
    # subscribe to god-level assign + object ID based assign if ID provided in tuple
    names_of_assign_topics(assign_names)
    |> PubSub.subscribe(socket)

    # also subscribe to assigns for current user
    self_subscribe(
      socket,
      assign_names
    )
  end

  @doc "Subscribe to assigns targeted at the current account/user"
  def self_subscribe(%Phoenix.LiveView.Socket{} = socket, assign_names)
      when is_list(assign_names) or is_atom(assign_names) or
             is_binary(assign_names) do
    target_ids = current_account_and_or_user_ids(socket)

    if is_list(target_ids) and target_ids != [] do
      target_ids
      |> names_of_assign_topics(assign_names)
      |> PubSub.subscribe(socket)
    else
      debug(target_ids, "cannot_self_subscribe")
    end

    socket
  end

  @doc """
  For each component socket whose `state_key` is `:requested` (eg. a follow or join button showing a pending request), subscribes this LiveView process, once, to where the answer will be broadcast (`Bonfire.Social.Requests.answered_topic/2`), so the button changes when the answer arrives. Returns what it was given.

  Called from a component's `update_many`, which runs in the LiveView process (a preload run in a Task comes back to it as an update).
  """
  def listen_for_request_answers(sockets, state_key) when is_list(sockets) do
    Enum.each(sockets, fn
      %Phoenix.LiveView.Socket{} = socket ->
        assigns = assigns(socket)

        with :requested <- assigns[state_key],
             user_id when is_binary(user_id) <- current_user_id(socket),
             object_id when is_binary(object_id) <-
               e(assigns, :object_id, nil) || id(e(assigns, :object, nil)) do
          Bonfire.Common.Utils.maybe_apply(Bonfire.Social.Requests, :answered_topic, [
            user_id,
            object_id
          ])
          |> PubSub.subscribe_once(socket)
        end

      _ ->
        nil
    end)

    sockets
  end

  def listen_for_request_answers(other, _state_key), do: other

  def cast_self(socket, assigns_to_broadcast) do
    assign_target_ids = current_account_and_or_user_ids(socket)

    if assign_target_ids != [] do
      assign_and_broadcast(socket, assigns_to_broadcast, assign_target_ids)
    else
      debug(
        "cast_self: Cannot send via PubSub without an account and/or user in socket. Falling back to setting an assign in the current view and component."
      )

      send_self(socket, assigns_to_broadcast)
    end
  end

  def send_self(socket \\ nil, assigns) do
    assigns = assigns_clean(assigns)
    send(self(), {:assign, assigns})
    if not is_nil(socket), do: assign_generic(socket, assigns)
  end

  def send_self_global(socket \\ nil, assigns) do
    assigns = assigns_clean(assigns)
    send(self(), {:assign_global, assigns})

    if not is_nil(socket),
      do:
        socket
        |> assign_generic(assigns)
        |> put_context(assigns)
  end

  def redirect_self(to) do
    send(self(), {:redirect, to})
  end

  @doc "Warning: this will set assigns for any/all users who subscribe to them. You want to `cast_self/2` instead if dealing with user-specific actions or private data."
  def cast_public(socket, assigns_to_broadcast) do
    assign_and_broadcast(socket, assigns_to_broadcast)
  end

  defp assign_and_broadcast(
         socket,
         assigns_to_broadcast,
         assign_target_ids \\ []
       ) do
    assigns_broadcast(assigns_to_broadcast, assign_target_ids)
    assign_generic(socket, assigns_to_broadcast)
  end

  defp assigns_broadcast(assigns, assign_target_ids)

  defp assigns_broadcast(assigns, assign_target_ids) when is_list(assigns) do
    assigns_clean(assigns)
    |> Enum.each(&assigns_broadcast(&1, assign_target_ids))
  end

  # defp assigns_broadcast({{assign_name, assign_id}, data}, assign_target_ids) do
  #   names_of_assign_topics([assign_id] ++ assign_target_ids, assign_name)
  #   |> PubSub.broadcast({:assign, {assign_name, data}})
  # end
  defp assigns_broadcast({assign_name, data}, assign_target_ids) do
    names_of_assign_topics(assign_target_ids, assign_name)
    |> PubSub.broadcast({:assign, {assign_name, assigns_clean(data)}})
  end

  defp names_of_assign_topics(assign_target_ids \\ [], assign_names)

  defp names_of_assign_topics(assign_target_ids, assign_names)
       when is_list(assign_names) do
    Enum.map(assign_names, &names_of_assign_topics(assign_target_ids, &1))
  end

  defp names_of_assign_topics(assign_target_ids, {assign_name, assign_id}) do
    names_of_assign_topics([assign_id] ++ assign_target_ids, assign_name)
  end

  defp names_of_assign_topics(assign_target_ids, assign_name)
       when is_list(assign_target_ids) and length(assign_target_ids) > 0 do
    debug(assign_identified_object: {assign_name, assign_target_ids})

    ([{:assign, assign_name}] ++ assign_target_ids)
    |> Enum.map(&maybe_to_string/1)
    |> Enum.join(":")
  end

  defp names_of_assign_topics(_, assign_name) do
    debug(assign_god_level_object: {assign_name})
    {:assign, assign_name}
  end

  @doc """
  Run a function and expects tuple.
  If anything else is returned, like an error, a flash message is shown to the user.
  """
  def undead_mount(socket, fun) do
    # Set up process monitoring
    Process.flag(:trap_exit, true)

    ErrorHandling.undead(socket, fun, {:mount, :ok})
  end

  def undead_on_mount(socket, fun), do: ErrorHandling.undead(socket, fun, {:mount, :halt})
  def undead_update(socket, fun), do: ErrorHandling.undead(socket, fun, {:update, :ok})
  def undead_render(assigns, fun), do: ErrorHandling.undead(assigns, fun, {:render, nil})

  def maybe_last_sentry_event_id() do
    if Bonfire.Common.Errors.maybe_sentry_dsn() do
      with {id, _source} when is_binary(id) <-
             maybe_apply(Sentry, :get_last_event_id_and_source, [], fallback_return: nil) do
        id
      else
        _ ->
          nil
      end
    end
  end

  def redirect_to(socket_or_conn, to \\ nil, opts \\ [])

  def redirect_to(socket, to, opts) when is_nil(to) or to == "" do
    redirect_to(socket, path_fallback(socket, opts), opts)
  end

  def redirect_to(%Phoenix.LiveView.Socket{redirected: nil} = socket, to, opts) do
    if is_binary(to) and to == current_url(socket) and opts[:reload] != true do
      # the page it's on: redirecting would load it again, and whatever sent it here would redirect again, forever. Only the exact URL, so another query on the same path still goes. The caller's own fallback if it gave one, else it stays. A caller that reloads on purpose (an event handler refreshing the page after a change) passes `reload: true`
      case opts[:fallback] do
        fallback when is_binary(fallback) and fallback != to ->
          redirect_to(socket, fallback, Keyword.delete(opts, :fallback))

        _ ->
          warn(to, "not redirecting a socket to the page it's already on")
          socket
      end
    else
      debug(to, "redirect socket to")
      # debug(socket)
      do_redirect_to(socket, redirect_opts(socket, to, opts))
    end
  end

  def redirect_to(%Phoenix.LiveView.Socket{redirected: already} = socket, to, _opts) do
    warn(to, "socket already prepared to redirect to #{inspect(already)}, so cannot redirect to")
    socket
  end

  def redirect_to(%Plug.Conn{} = conn, to, opts) do
    debug(to, "redirect plug to")

    Phoenix.Controller.redirect(
      conn,
      redirect_opts(conn, to, opts)
    )
  rescue
    e ->
      # Never let a bad target/opts crash the request (e.g. an ArgumentError deep
      # in Phoenix.Controller.redirect). Log it and fall back to a safe path.
      error(e, "could not redirect to #{inspect(to)}, falling back")
      warn(opts, "bad opts")

      # Route by shape so the fallback itself can't re-raise: Phoenix 1.8 rejects
      # full URLs passed to `to:` (only `external:` allows them).
      fallback_opt =
        case path_fallback(conn, List.wrap(opts)) do
          "/" <> _ = path when path != to -> [to: path]
          "http" <> _ = url when url != to -> [external: url]
          _ -> [to: "/error?invalid_path"]
        end

      Phoenix.Controller.redirect(conn, fallback_opt)
  end

  def redirect_to(other, to, _opts) do
    # expected a Socket or Conn
    error(other, "An error occurred when trying to redirect to: #{inspect(to)}")
  end

  defp do_redirect_to(%Phoenix.LiveView.Socket{redirected: nil} = socket, opts) do
    if opts[:to] && socket_connected?(socket) do
      Phoenix.LiveView.push_navigate(
        socket,
        opts
      )
    else
      Phoenix.LiveView.redirect(
        socket,
        opts
      )
    end
  rescue
    e in ArgumentError ->
      path_fallback = path_fallback(socket, opts)
      error(e, "could not redirect")
      debug(opts, "bad opts")

      if path_fallback != opts[:to] and path_fallback != opts[:external],
        do: redirect_to(socket, path_fallback),
        else: socket

    e in RuntimeError ->
      error(e, "could not redirect")
      socket
  end

  # defp redirect_opts(conn, to, type) when type in [:to, :external, :maybe_external],
  #   do: redirect_opts(conn, to, type: type)

  defp redirect_opts(conn, to, opts) do
    opts = List.wrap(opts)

    # guard against a non-binary redirect target (e.g. an `:ok`/atom leaking through),
    # which would otherwise crash deep in Phoenix with a cryptic `html_escape` error
    to =
      cond do
        is_binary(to) or is_nil(to) ->
          to

        true ->
          error(to, "redirect_to: ignoring non-binary redirect target, using fallback instead")
          nil
      end

    type =
      case opts[:type] || opts[:external] do
        nil ->
          :to

        :to ->
          :to

        :external ->
          :external

        true ->
          :external

        :maybe_external ->
          case to do
            "http" <> _ -> :external
            "/" <> _ -> :to
            nil -> :to
            _ -> :external
          end
      end

    opts
    |> Keyword.put(type, to || path_fallback(conn, opts))
    |> Keyword.drop([:type, :reload])
    |> debug("opts")
  end

  def patch_to(socket_or_conn, to \\ nil, opts \\ [])

  def patch_to(socket_or_conn, %URI{path: path}, opts) do
    patch_to(socket_or_conn, path, opts)
  end

  def patch_to(socket, to, opts) when is_nil(to) or to == "" do
    patch_to(socket, path_fallback(socket, opts), opts)
  end

  def patch_to(%Phoenix.LiveView.Socket{} = socket, to, opts) when is_binary(to) do
    debug(to, "patch socket to")

    Phoenix.LiveView.push_patch(
      socket,
      [to: to] ++ List.wrap(opts)
    )
  rescue
    e in ArgumentError ->
      error(e)
      patch_to(socket, path_fallback(socket, opts))
  end

  def patch_to(%Phoenix.LiveView.Socket{} = socket, _, opts) do
    patch_to(socket, path_fallback(socket, opts))
  end

  def patch_to(conn, to, opts) do
    redirect_to(conn, to, opts)
  end

  def path_fallback(socket_or_conn, opts) do
    opts[:fallback] || current_url(socket_or_conn) ||
      (err(opts, "Tried redirecting to invalid path") && "/error?invalid_path")
  end

  def maybe_push_event(%Phoenix.LiveView.Socket{} = socket, name, data) do
    debug(data, name)

    Phoenix.LiveView.push_event(socket, name, data)
  end

  def maybe_push_event(conn, name, _data) do
    debug(name, "No socket, so could not push_event")
    conn
  end

  def assign_flash(socket_or_conn, type, message, assigns \\ %{}, pid \\ self())

  def assign_flash(%Phoenix.LiveView.Socket{assigns: %{}} = socket, type, message, assigns, pid) do
    # info(message, type)

    if Phoenix.LiveView.connected?(socket) do
      Bonfire.UI.Common.Notifications.receive_flash(
        Map.put(assigns, type, message),
        pid,
        assigns(socket)[:__context__]
      )

      Phoenix.LiveView.put_flash(socket, type, message)
    else
      # for non-live
      Phoenix.LiveView.put_flash(socket, type, string_for_cookie(message))
    end
  end

  def assign_flash(%Phoenix.LiveView.Socket{} = socket, type, message, assigns, pid) do
    # warn(message, "Could not assign flash message, because assigns are not in socket")
    Bonfire.UI.Common.Notifications.receive_flash(Map.put(assigns, type, message), pid)
    socket
  end

  def assign_flash(%Plug.Conn{} = conn, type, message, assigns, _pid) do
    # info(message, type)

    conn
    |> Plug.Conn.fetch_session()
    |> Phoenix.Controller.fetch_flash()
    |> Phoenix.Controller.put_flash(type, string_for_cookie(message))
    |> assign_generic(assigns)
  end

  def assign_flash({:noreply, socket}, type, message, assigns, pid) do
    {:noreply, assign_flash(socket, type, message, assigns, pid)}
  end

  def assign_flash({:ok, socket}, type, message, assigns, pid) do
    {:ok, assign_flash(socket, type, message, assigns, pid)}
  end

  def assign_flash(other, type, message, assigns, pid) do
    case e(other, :socket, nil) do
      %Phoenix.LiveView.Socket{} = socket ->
        assign_flash(socket, type, message, assigns, pid)

      _ ->
        warn(other, "Expected a conn or socket")

        Bonfire.UI.Common.Notifications.receive_flash(Map.put(assigns, type, message), pid)

        other
    end
  end

  def maybe_assign_context(socket, %{__context__: assigns}) do
    debug(assigns, "assign updated data with settings")

    socket
    |> assign_global(assigns)
  end

  def maybe_assign_context(socket, %{id: "3SERSFR0MY0VR10CA11NSTANCE", json: settings}) do
    debug(settings, "assign updated instance settings")

    socket
    |> assign_global(instance_settings: settings)
  end

  def maybe_assign_context(socket, ret) do
    debug(ret, "cannot assign updated data with settings")
    socket
  end

  @doc "As `maybe_assign_context/2`, for a stateful component whose saved setting is also drawn by the page around it: `assign_global/2` only reaches the component's own context, as `live_handler_via_module` isn't set on the socket its handler gets. Setting it there makes every component's `assign_global/2` redraw the page, which then passes components their old props back (eg. a thread's layout)."
  def maybe_send_context(socket, %{__context__: assigns}), do: send_self_global(socket, assigns)

  def maybe_send_context(socket, %{id: "3SERSFR0MY0VR10CA11NSTANCE", json: settings}),
    do: send_self_global(socket, instance_settings: settings)

  def maybe_send_context(socket, _ret), do: socket

  defp string_for_cookie(message) when byte_size(message) > 2000,
    do: binary_part(message, 0, 2000)

  defp string_for_cookie(message), do: message

  def assign_error(socket, msg, pid \\ self())

  def assign_error(socket, code, pid) when is_atom(code) do
    if module_enabled?(Bonfire.Fail) do
      %{message: message} = Bonfire.Fail.fail(code)
      assign_error(socket, message, pid)
    else
      assign_error(socket, to_string(code), pid)
    end
  end

  def assign_error(socket, msg, pid) do
    assigns = %{error_sentry_event_id: maybe_last_sentry_event_id()}

    socket
    |> assign_generic(assigns)
    |> assign_flash(:error, Errors.error_msg(msg), assigns, pid)
  end

  @doc "Stores the files uploaded to `upload_field`, returning the stored media, in upload order."
  def live_upload_files(module \\ nil, upload_field \\ :files, current_user, metadata, socket) do
    live_upload_files_by_ref(module, upload_field, current_user, metadata, socket)
    |> Enum.map(fn {_ref, media} -> media end)
  end

  @doc """
  For a composer that publishes a body with its uploads (a post, event, page, poll or message): stores the files uploaded to `:files`, and puts each one the body places as `upload:<ref>` at its stored URL (see `Bonfire.Files.InlineMedia.swap_upload_refs/2`). The body is in `attrs` at `opts[:body_path]`, by default `[:post_content, :html_body]`, or at each of `opts[:body_paths]`, where `:each` stands for every value of a map or list (eg. `[:choices, :each, :name]` for a poll's options). Returns `{attrs, media}`, the media in upload order. If any file fails to upload it returns `{:error, message}` instead, the message naming each file that failed (by its upload entry's `client_name`) and why, and consumes nothing: every entry stays in the upload so the user can remove the failed one and send again.
  """
  def live_upload_files_into(attrs, current_user, metadata, socket, opts \\ []) do
    with {:ok, uploaded} <- live_upload_files_checked(current_user, metadata, socket) do
      body_paths = opts[:body_paths] || [opts[:body_path] || [:post_content, :html_body]]

      attrs = Enum.reduce(body_paths, attrs, &swap_upload_refs_at(&2, &1, uploaded))

      {attrs,
       Enum.map(uploaded, fn {_ref, media} -> media end) ++ picked_media(current_user, metadata)}
    end
  end

  @doc """
  The media picked in the composer from the author's own (see its media picker), which `metadata` (the form's `upload_metadata`) carries as `upload_metadata[<media id>][media_id]`, beside its `alt`: the same `Media`, so it's attached again rather than uploaded again. Only the author's own media are taken (one query). An alt text that differs from the stored one is saved on the `Media`, so it changes for every post using it.
  """
  def picked_media(current_user, metadata) when is_map(metadata) do
    picked =
      for {_key, %{"media_id" => id} = fields} <- metadata,
          is_binary(id) and id != "",
          into: %{},
          do: {id, fields}

    with [_ | _] = ids <- Map.keys(picked),
         {:ok, media} <-
           maybe_apply(Bonfire.Files.Media, :many, [[id: ids, creator: id(current_user)]],
             fallback_return: {:ok, []}
           ) do
      Enum.map(media, &maybe_save_picked_alt(current_user, &1, picked[&1.id]["alt"]))
    else
      _ -> []
    end
  end

  def picked_media(_current_user, _metadata), do: []

  defp maybe_save_picked_alt(current_user, media, alt) when is_binary(alt) do
    alt = String.trim(alt)

    if alt != "" and
         alt != maybe_apply(Bonfire.Files.Media, :media_alt, [media, false], fallback_return: nil) do
      case maybe_apply(
             Bonfire.Files.Media,
             :update,
             [current_user, media, %{metadata: Map.put(media.metadata || %{}, "alt", alt)}],
             fallback_return: nil
           ) do
        {:ok, updated} -> updated
        _ -> media
      end
    else
      media
    end
  end

  defp maybe_save_picked_alt(_current_user, media, _alt), do: media

  defp swap_upload_refs_at(body, [], uploaded) when is_binary(body) do
    maybe_apply(Bonfire.Files.InlineMedia, :swap_upload_refs, [body, uploaded],
      fallback_return: body
    )
  end

  defp swap_upload_refs_at(values, [:each | path], uploaded) when is_map(values) do
    Map.new(values, fn {key, value} -> {key, swap_upload_refs_at(value, path, uploaded)} end)
  end

  defp swap_upload_refs_at(values, [:each | path], uploaded) when is_list(values) do
    Enum.map(values, &swap_upload_refs_at(&1, path, uploaded))
  end

  # form input may key by atom or string
  defp swap_upload_refs_at(%{} = map, [key | path], uploaded) do
    Enum.reduce(Enum.uniq([key, to_string(key)]), map, fn key, map ->
      case Map.fetch(map, key) do
        {:ok, value} -> Map.put(map, key, swap_upload_refs_at(value, path, uploaded))
        :error -> map
      end
    end)
  end

  defp swap_upload_refs_at(other, _path, _uploaded), do: other

  @doc "Like `live_upload_files/5`, as `{ref, media}` for each stored file (`ref` being its upload entry's), in upload order, eg. to put each stored file where the body has its `upload:<ref>`."
  def live_upload_files_by_ref(
        module \\ nil,
        upload_field \\ :files,
        current_user,
        metadata,
        socket
      ) do
    maybe_consume_uploaded_entries(socket, upload_field, fn meta, entry ->
      case upload_entry(module, current_user, metadata, meta, entry) do
        {:ok, uploaded} -> {:ok, uploaded}
        {:error, e} -> {:postpone, e}
      end
    end)
    |> filter_empty([])
    |> Enum.filter(&match?({_ref, uploaded} when not is_nil(uploaded), &1))
    |> Enum.reject(&match?({:error, _}, &1))
  end

  @doc """
  Like `live_upload_files_by_ref/5`, but all or nothing: `{:ok, [{ref, media}]}` if every file was stored, else `{:error, message}` naming each file that failed and why, with every entry left in the upload, so the user can remove the failed one and send again. The files stored before a later one failed are deleted (their `Media` and every stored version), so the next send doesn't store them twice.
  """
  def live_upload_files_checked(
        module \\ nil,
        upload_field \\ :files,
        current_user,
        metadata,
        socket
      ) do
    named_results =
      maybe_consume_uploaded_entries(socket, upload_field, fn meta, entry ->
        # stored from a copy: storing moves the file it is given, and the entry stays for the next send if this one fails
        {:postpone,
         {entry.client_name,
          with_copy(meta, fn meta ->
            upload_entry(module, current_user, metadata, meta, entry)
          end)}}
      end)

    results = Enum.map(named_results, fn {_name, result} -> result end)

    case for({:error, message} <- results, do: message) do
      [_ | _] = messages ->
        for {name, {:ok, {_ref, %{} = stored}}} <- named_results do
          delete_stored_upload(current_user, name, stored)
        end

        {:error, Enum.join(messages, " ")}

      [] ->
        # all stored: now drop the entries
        maybe_consume_uploaded_entries(socket, upload_field, fn _meta, _entry -> {:ok, nil} end)

        {:ok, for({:ok, {_ref, uploaded} = by_ref} <- results, not is_nil(uploaded), do: by_ref)}
    end
  end

  defp with_copy(%{path: path} = meta, fun) do
    copy = path <> ".copy"

    case File.cp(path, copy) do
      :ok ->
        try do
          fun.(%{meta | path: copy})
        after
          # a successful store moved the copy away already, so this finds nothing then
          File.rm(copy)
        end

      e ->
        error(e, "Could not copy the upload to store it")
        fun.(meta)
    end
  end

  # a failure here is logged, and the upload error is still what the user gets
  defp delete_stored_upload(current_user, name, stored) do
    case maybe_apply(
           Bonfire.Files.Media,
           :hard_delete,
           [nil, stored, [current_user: current_user]],
           fallback_return: {:error, :unavailable}
         ) do
      {:error, e} -> warn(e, "Could not delete the stored upload of #{name}")
      _ -> :ok
    end
  end

  defp upload_entry(module, current_user, metadata, %{path: path} = meta, entry) do
    debug(meta, "consume_uploaded_entries meta")
    debug(entry, "consume_uploaded_entries entry")

    with {:ok, uploaded} <-
           Bonfire.Common.Utils.maybe_apply(
             Bonfire.Files,
             :upload,
             [
               module,
               current_user,
               path,
               %{client_name: entry.client_name, metadata: metadata[entry.ref] || metadata},
               [move_original: true]
             ]
           )
           |> debug("uploaded?") do
      {:ok, {entry.ref, uploaded}}
    else
      {:error, %{message: reason} = e} when is_binary(reason) and reason != "" ->
        error(e, "#{reason}: #{entry.client_name}")

        {:error,
         l("Could not upload %{name}: %{reason}", name: entry.client_name, reason: reason)}

      e ->
        message = l("Could not upload %{name}", name: entry.client_name)
        error(e, message)
        {:error, message}
    end
  end

  def maybe_consume_uploaded_entries(
        %Phoenix.LiveView.Socket{} = socket,
        key,
        fun
      ) do
    Phoenix.LiveView.consume_uploaded_entries(socket, key, fun)
  rescue
    error in ArgumentError ->
      error(error, "Did not upload")
      info(__STACKTRACE__)
      []
  end

  def maybe_consume_uploaded_entries(_conn, key, _fun) do
    error(key, "Upload not currently implemented without LiveView")
    []
  end

  def maybe_consume_uploaded_entry(
        %Phoenix.LiveView.Socket{} = socket,
        key,
        fun
      ) do
    Phoenix.LiveView.consume_uploaded_entry(socket, key, fun)
  rescue
    error in ArgumentError ->
      info(__STACKTRACE__)
      error(error, "Did not upload")
  end

  def maybe_consume_uploaded_entry(_conn, key, _fun) do
    error(key, "Upload not implemented without LiveView")
    nil
  end

  @doc """
  Whether the (fetched) session carries a login, a DB-free check for plugs/layouts.

  Used to keep GUESTS COOKIELESS, with advantages:
  - GDPR: nothing to consent to; 
  - caching: no `Set-Cookie` busting shared caches on public pages; 
  - the `Bonfire.UI.Common.OverloadShedPlug` cookie-presence check stays a correct login discriminator. 

  Guest requests must never trigger a session WRITE, so e.g. the CSRF meta tag is only emitted when someone is logged in (guest LiveViews are dead renders that never connect, so the token would be useless to them anyway, while guest-usable FORMS like login/signup still generate their own hidden token + session write, the strictly-necessary case).
  """
  def session_logged_in?(%Plug.Conn{} = conn) do
    !!(Plug.Conn.get_session(conn, :current_account_id) ||
         Plug.Conn.get_session(conn, :current_user_id))
  rescue
    # session not fetched (e.g. error/static paths)
    _ -> false
  end

  @go_cookie "_bonfire_go"

  @doc """
  Save a `go` redirection path (for redirecting somewhere after auth flows), in an encrypted cookie of its own that the browser deletes after `[Bonfire.UI.Common, :go_after_max_age]` (15 minutes by default).

  Not in the session, which lasts for weeks: there, the target of a flow someone abandoned (an OAuth authorization, say) waited for their next sign-in and took them back into it.
  """
  def set_go_after(conn, path \\ nil) do
    path = path || conn.request_path

    # Plug.Conn.put_session(
    #   conn,
    #   :go,
    #   path
    # )
    conn
    # for the rest of this request, as the cookie only comes back with the next one
    |> Plug.Conn.put_private(:bonfire_go_after, path)
    |> Plug.Conn.put_resp_cookie(@go_cookie, path,
      encrypt: true,
      max_age: div(go_after_max_age(), 1000),
      http_only: true,
      # sent on the top-level GET back from an external identity provider
      same_site: "Lax",
      secure: System.get_env("PUBLIC_PORT") == "443"
    )
  end

  defp go_after_max_age,
    do:
      Config.get([Bonfire.UI.Common, :go_after_max_age], to_timeout(minute: 15),
        name: l("Sign-in return path lifetime"),
        description: l("How long to remember where to go after signing in, in milliseconds.")
      )

  @doc """
  Where to go after signing in, as `set_go_after/2` saved it: earlier in this request, or in the cookie the browser sent back, if it hasn't expired it. A cookie that doesn't decrypt (planted, or from another key) is dropped by Plug.
  """
  def go_after(conn) do
    conn.private[:bonfire_go_after] ||
      conn
      |> Plug.Conn.fetch_cookies(encrypted: [@go_cookie])
      |> Map.get(:cookies, %{})
      |> Map.get(@go_cookie)
  end

  # used once, so a later sign-in doesn't go there again. Also clears a target stored in the session before it moved to its own cookie
  defp forget_go(conn) do
    conn
    |> Plug.Conn.delete_session(:go)
    |> Plug.Conn.put_private(:bonfire_go_after, nil)
    |> Plug.Conn.delete_resp_cookie(@go_cookie)
  end

  @doc "Stashes a `:go` return path from a params map's `\"go\"`/`:go` key (via `set_go_after/2`) when present, else returns the conn unchanged."
  def maybe_set_go_after(conn, params) when is_map(params) do
    case params["go"] || Map.get(params, :go) do
      go when is_binary(go) and go != "" -> set_go_after(conn, go)
      _ -> conn
    end
  end

  @doc """
  Generate a query string adding a `go` redirection path to the URI (for redirecting somewhere after auth flows).
  It is recommended to use `set_go_after/2` where possible instead.
  """
  def go_query(url) when is_binary(url),
    do: "?" <> Plug.Conn.Query.encode(go: url)

  def go_query(conn), do: "?" <> Plug.Conn.Query.encode(go: conn.request_path)

  @doc "copies the `go` param into a query string, if any"
  def copy_go(%{go: go}) when is_binary(go) and go != "",
    do: "?" <> Plug.Conn.Query.encode(go: go)

  def copy_go(%{"go" => go}) when is_binary(go) and go != "",
    do: "?" <> Plug.Conn.Query.encode(go: go)

  def copy_go(_), do: ""

  def redirect_to_previous_go(conn, params, default, current_path) do
    # debug(conn.request_path)
    # was `Plug.Conn.get_session(conn, :go)`, before the target moved to a cookie of its own
    case go_after(conn)
         |> go_where?(params, default, current_path) do
      # TODO: add a configurable hook so these can be defined in the relevant extension
      [to: "/oauth/authorize?" <> query] ->
        conn = forget_go(conn)

        Bonfire.Common.Utils.maybe_apply(
          Bonfire.OpenID.Web.Oauth.AuthorizeController,
          :from_query_string,
          [conn, query]
        )

      [to: "/openid/authorize?" <> query] ->
        conn = forget_go(conn)

        Bonfire.Common.Utils.maybe_apply(
          Bonfire.OpenID.Web.Openid.AuthorizeController,
          :from_query_string,
          [conn, query]
        )

      where ->
        conn
        |> forget_go()
        |> Phoenix.Controller.redirect(where)
    end
  end

  defp go_where?(session_go, params, default, current_path) do
    case session_go do
      go when is_binary(go) and current_path != go ->
        # Internal paths and full local URLs are always fine; a non-internal
        # (external) `go` is only honored when its origin is on the embed
        # allow-list — otherwise fall back to the default to avoid open redirects.
        if internal_go_path?(go) or Bonfire.UI.Common.EmbedOrigins.allowed?(go),
          do: go_redirect_opt(go),
          else: [to: default]

      _ ->
        # |> debug
        go =
          ed(params, :go, nil) || e(params, :data, :go, nil) || e(params, :changes, :go, nil) ||
            e(params, :source, :changes, :go, nil) || default

        if current_path != go and
             (internal_go_path?(go) or Bonfire.UI.Common.EmbedOrigins.allowed?(go)),
           do: go_redirect_opt(go),
           else: [to: default]
    end
    |> debug()
  end

  # Callers (`go_where?`) only reach here for internal paths or allow-listed
  # external origins, so an `external:` redirect here is already vetted.
  defp go_redirect_opt("http" <> _ = url), do: [external: url]
  defp go_redirect_opt(path), do: [to: path]

  @doc """
  Whether a `go` target stays on this instance: a local path (a single leading `/`, so neither `//host` nor `/\\host`, which browsers read as another host), or an absolute URL whose scheme, host and port are exactly this instance's (no userinfo, so a look-alike such as `https://our.host@evil.example` never passes).
  """
  def internal_go_path?("/" <> rest = url) do
    not String.starts_with?(rest, ["/", "\\"]) and not String.match?(url, ~r/[\x00-\x1f\x7f]/)
  end

  def internal_go_path?(url) when is_binary(url) do
    with %URI{scheme: scheme, host: host, port: port, userinfo: nil, authority: authority}
         when scheme in ["http", "https"] and is_binary(host) <- URI.parse(url),
         %URI{scheme: local_scheme, host: local_host, port: local_port} <-
           URI.parse(Bonfire.Common.URIs.base_url()) do
      host = String.downcase(host)

      # `URI.parse/1` is lenient (it reads `host:4000.evil.local` as host `host`, port 4000), so the authority must be exactly the host, optionally followed by the port
      String.downcase(authority) in [host, "#{host}:#{port}"] and
        not String.match?(url, ~r/[\x00-\x1f\x7f\\]/) and
        {scheme, host, port} == {local_scheme, String.downcase(local_host || ""), local_port}
    else
      _ -> false
    end
  end

  def internal_go_path?(_), do: false

  @doc """
  Whether this instance has a code of conduct at all.

  `/conduct` is always a route and shows whatever `[:bonfire, :terms, :conduct]` holds, so an instance that set nothing has a page with nothing on it. One question with two readers: whether the footer links there, and whether a getting-started step asks anybody to read it.

  Not in `Bonfire.UI.Common.RuntimeConfig`, where the step that uses it is declared, because a config module's `import Config` and this module's `Config` are different modules and cannot both be in scope.
  """
  def code_of_conduct_set? do
    not is_nil(
      Config.get([:bonfire, :terms, :conduct], nil,
        name: l("Code of conduct"),
        description: l("What this instance expects of the people on it.")
      )
    )
  end

  def maybe_cute_gif do
    opts =
      Config.get(:cute_gifs, nil,
        name: l("Cute GIFs"),
        description: l("Settings for cute GIFs shown in the interface.")
      )

    if opts[:num] && opts[:num] > 0 do
      "/#{opts[:dir]}#{Enum.random(1..opts[:num])}.gif"
    end
  end

  def maybe_loading_msg do
    msgs =
      Config.get(
        :loading_messages,
        [
          l("Loading..."),
          l("Communing with the fediverse..."),
          l("Another world is loading..."),
          l("Seizing the means of communication..."),
          l("Manifesting digital commons..."),
          l("Decentralising all the things..."),
          l("Tuning into the mycelial network..."),
          l("Queering the database..."),
          l("Liberating your data..."),
          l("Building solidarity networks..."),
          l("Organising the bits...")
        ],
        name: l("Loading messages"),
        description:
          l(
            "Some short messages to show (picked randomly each time) when the page or something is loading."
          )
      )

    Enum.random(msgs)
  end

  def hero_icons_list do
    with {:ok, list} <- :application.get_key(:surface_heroicons, :modules) do
      list
      |> Enum.filter(&(&1 |> Module.split() |> Enum.at(1) == "Solid"))
      |> debug()
      |> Enum.map(
        &{&1
         |> Module.split()
         |> Enum.at(2)
         |> to_string()
         |> String.trim_trailing("Icon")
         |> Recase.to_sentence(), &1}
      )
      |> Map.new()

      # |> Enum.reduce(user_data, fn m, acc -> apply(m, :create, acc) end)
    end
  end

  def the_object(assigns) do
    e(assigns, :object, nil) || e(assigns, :activity, :object, nil) ||
      e(assigns, :object_id, nil) || e(assigns, :activity, :object_id, nil) ||
      e(assigns, :id, nil)
  end

  def update_many_async(assigns_sockets, opts) when is_list(assigns_sockets) do
    {current_user, opts} = opts_for_update_many_async(List.first(assigns_sockets), opts)
    update_many_async(current_user, assigns_sockets, opts)
  end

  def update_many_async(current_user, assigns_sockets, opts) when is_list(assigns_sockets) do
    case prepare_update_many_async(assigns_sockets, opts[:mode], opts) do
      nil ->
        #  skipped, return original sockets/assigns
        maybe_assign_provided(assigns_sockets, !opts[:return_assigns_socket_tuple])

      {:async, preload_status_key, preload_fn, list_of_ids, list_of_components}
      when is_function(preload_fn, 3) ->
        # actually do the preload async
        debug(preload_fn, "preloading using async :-)")
        {_, socket} = List.first(assigns_sockets)
        pid = self()

        apply_task(
          :start_async,
          fn ->
            preload_fn.(list_of_components, list_of_ids, current_user)
            |> Enum.each(fn
              {component_id, %{} = assigns} ->
                # debug(assigns, "ahjkjhkh")

                maybe_send_update(
                  opts[:caller_module],
                  component_id,
                  Map.put(assigns, preload_status_key, true),
                  pid
                )

              other ->
                warn(other, "skip sending assigns")
            end)

            # send(pid, :preload_done)
          end,
          socket: socket,
          id: opts[:id]
        )

        # while the async stuff is running, return the original assigns
        maybe_assign_provided(assigns_sockets, !opts[:return_assigns_socket_tuple])

      {:inline, preload_status_key, preload_fn, list_of_ids, list_of_components}
      when is_function(preload_fn, 3) ->
        #  return inline
        debug(preload_fn, "preloading inline")

        preloaded_assigns = preload_fn.(list_of_components, list_of_ids, current_user)

        # |> debug("preloaded assigns for components")

        assigns_sockets
        |> Enum.map(fn {%{id: component_id} = assigns, socket} ->
          socket
          |> maybe_assign_provided(
            assigns
            |> Map.merge(e(preloaded_assigns, component_id, %{}))
            |> Map.put(preload_status_key, true),
            !opts[:return_assigns_socket_tuple]
          )
        end)

      # return updated sockets/assigns
      assigns_sockets_or_sockets ->
        assigns_sockets_or_sockets
    end
  end

  @doc "Like `update_many_async/3`, but to run several update/preload functions in parallel"
  def batch_update_many_async(assigns_sockets, many_opts, opts)
      when is_list(assigns_sockets) and is_list(many_opts) and is_list(opts) do
    {current_user, opts} = opts_for_update_many_async(List.first(assigns_sockets), opts)

    batch_update_many_async(current_user, assigns_sockets, many_opts, opts)
  end

  def batch_update_many_async(current_user, assigns_sockets, many_opts, opts)
      when is_list(assigns_sockets) and is_list(many_opts) and is_list(opts) do
    # IO.inspect(many_opts, label: "many_opts")
    # while the async stuff is running, return the original assigns
    case many_opts
         |> Enums.filter_empty([])
         |> Enum.map(fn single_opts ->
           prepare_update_many_async(assigns_sockets, opts[:mode], single_opts)
         end) do
      nil ->
        nil

      [] ->
        nil

      prepared_groups ->
        prepared_groups =
          prepared_groups
          |> Enum.group_by(fn
            nil ->
              nil

            tuple when is_tuple(tuple) ->
              elem(tuple, 0)

            other ->
              error(other, "unexpected")
              nil
          end)
          |> debug("prepared_groups")

        case Map.get(prepared_groups, :async) do
          nil ->
            nil

          async_groups ->
            {_, socket} = List.first(assigns_sockets)
            pid = self()

            apply_task(
              :start_async,
              fn ->
                {preload_status_keys, preloaded_assigns} =
                  do_batch_preloads(async_groups, current_user)

                preloaded_assigns
                |> Enum.each(fn
                  {component_id, %{} = assigns} ->
                    # debug(assigns, "ahjkjhkh")

                    maybe_send_update(
                      opts[:caller_module],
                      component_id,
                      Map.merge(assigns, preload_status_keys),
                      pid
                    )

                  other ->
                    warn(other, "skip sending assigns")
                end)

                # end async ops
              end,
              socket: socket,
              id: opts[:id]
            )

            nil
        end

        case Map.get(prepared_groups, :inline) do
          nil ->
            nil

          async_groups ->
            {preload_status_keys, preloaded_assigns} =
              do_batch_preloads(async_groups, current_user)

            assigns_sockets
            |> Enum.map(fn {%{id: component_id} = assigns, socket} ->
              socket
              |> maybe_assign_provided(
                assigns
                |> Map.merge(e(preloaded_assigns, component_id, %{}))
                |> Map.merge(preload_status_keys),
                !opts[:return_assigns_socket_tuple]
              )
            end)
        end
    end ||
      maybe_assign_provided(assigns_sockets, !opts[:return_assigns_socket_tuple])
  end

  defp do_batch_preloads(async_groups, current_user) do
    async_data =
      async_groups
      |> Enum.map(fn {_mode, preload_status_key, preload_fn, list_of_ids, list_of_components} ->
        # Note: no need to use :start_async here as this function is already called within an async task
        Utils.apply_task(:async, fn ->
          # ^ same as `Task.async/1` but supports multi-tenancy
          {preload_status_key, preload_fn.(list_of_components, list_of_ids, current_user)}
        end)
      end)
      # long timeout for now - TODO: configurable
      |> Task.await_many(5_000_000)
      |> debug("parallel done")

    preload_status_keys =
      Keyword.keys(async_data)
      |> debug("preload_status_keys")
      |> Map.new(fn preload_status_key -> {preload_status_key, true} end)
      |> debug()

    async_data =
      async_data
      |> Enum.reduce(%{}, fn {_preload_status_key, group_map}, acc ->
        acc
        |> Enums.deep_merge(group_map, replace_lists: true)

        # |> Map.merge(%{extra_assigns: %{^preload_status_key => true}})
      end)
      |> debug("merge done")

    {preload_status_keys, async_data}
  end

  def opts_for_update_many_async({assigns, socket}, opts) do
    env = Config.env()

    connected? = user_socket_connected?(socket) || user_socket_connected?(assigns)

    current_user = current_user(assigns) || current_user(socket)

    live_update_many_preload_mode =
      opts[:live_update_many_preload_mode] || live_update_many_preload_mode()

    mode =
      cond do
        live_update_many_preload_mode == :skip -> :wait
        live_update_many_preload_mode == :inline -> :inline
        connected? == true and env != :test and not is_nil(opts[:caller_module]) -> :async
        live_update_many_preload_mode == :user_async_or_skip -> :skip
        env != :test and not is_nil(current_user) -> :wait
        true -> :inline
      end

    {current_user,
     opts ++
       [
         mode: mode,
         showing_within: e(assigns, :showing_within, nil)
       ]}
  end

  # @decorate time()
  defp prepare_update_many_async(assigns_sockets, mode, opts) do
    mode =
      case opts[:live_update_many_preload_mode] do
        :skip -> :wait
        :inline -> :inline
        _ -> mode
      end
      |> debug("mode")

    if mode in [:async, :inline] do
      with {:ok, preload_status_key, list_of_ids, list_of_components} <-
             prepare_components_for_update_many(
               assigns_sockets,
               opts[:assigns_to_params_fn],
               opts
             ) do
        {mode, preload_status_key, opts[:preload_fn], list_of_ids, list_of_components}
      end
    else
      debug("wait to preload once socket is connected")

      nil
    end
  end

  defp prepare_components_for_update_many(assigns_sockets, assigns_to_params_fn, opts)
       when is_function(assigns_to_params_fn, 1) do
    preload_status_key = opts[:preload_status_key] || :preloaded_async_assigns

    list_of_components =
      assigns_sockets
      # |> debug("list of assigns")
      #  avoid re-preloading
      |> Enum.filter(fn {assigns, _socket} ->
        is_nil(
          Map.get(
            assigns,
            opts[:skip_if_set] || preload_status_key
          )
        )
      end)
      # |> IO.inspect(label: "process these assigns")
      |> Enum.map(fn
        {assigns, _socket} -> assigns_to_params_fn.(assigns)
      end)

    # |> debug("list_of_components")

    if list_of_components == [] do
      nil
    else
      list_of_ids =
        list_of_components
        |> Enum.map(fn %{object_id: object_id} ->
          object_id
        end)
        |> filter_empty([])
        |> Enum.uniq()

      {:ok, preload_status_key, list_of_ids, list_of_components}
    end
  end

  # NOTE: no ProcessTree read here, nothing sets the key as a process override (and in test env `Config.get` already checks the process tree), while a MISS walked the whole ancestry on every live-update batch
  defp live_update_many_preload_mode,
    do:
      Config.get(:live_update_many_preload_mode, nil,
        name: l("Live Update Preload Mode"),
        description: l("How to preload data during live updates (technical setting).")
      )

  def uniq_assign(list_of_components, field) do
    case list_of_components
         |> Enum.map(&ed(&1, field, nil))
         #  |> debug("all assigns for #{field}")
         |> Enum.uniq() do
      [] ->
        nil

      [nil] ->
        nil

      [val] ->
        val

      [val | _] = list ->
        warn(list, "more than one kind of #{field}, using the first for now")
        val
    end
  end

  defp maybe_assign_provided(assigns_sockets, false), do: assigns_sockets

  defp maybe_assign_provided(assigns_sockets, _true) when is_list(assigns_sockets) do
    assigns_sockets
    |> Enum.map(fn {assigns, socket} ->
      socket
      |> assign_generic(assigns)
    end)
  end

  defp maybe_assign_provided(socket, assigns, false), do: {assigns, socket}

  defp maybe_assign_provided(socket, assigns, _true),
    do: socket |> assign_generic(assigns)

  def can?(subject, verbs, object, opts \\ []) do
    if Bonfire.Common.Extend.module_enabled?(Bonfire.Boundaries) do
      maybe_apply(Bonfire.Boundaries, :can?, [subject, verbs, object, opts])
    else
      opts[:fallback] || false
    end
  end

  @doc """
  Inserts one or many items in an existing stream.
  See `Phoenix.LiveView.stream_insert/4` for opts.
  """
  def maybe_stream_insert(%{assigns: %{streams: streams}} = socket, name, items, _opts)
      when is_nil(streams) or streams == %{} do
    error(
      items,
      "Invalid stream '#{name}' to render data in. Will set as regular assign instead"
    )

    socket
    |> assign_generic(name, items)
  end

  def maybe_stream_insert(%{assigns: %{streams: _}} = socket, name, items, opts)
      when is_list(items) do
    Phoenix.LiveView.stream(socket, name, items, opts)
  end

  def maybe_stream_insert(%{assigns: %{streams: _}} = socket, name, item, opts) do
    debug(opts)

    if opts[:reset] do
      Phoenix.LiveView.stream(socket, name, [item], opts)
    else
      Phoenix.LiveView.stream_insert(socket, name, item, opts)
    end
  end

  def maybe_stream_insert(socket, name, items, _opts) do
    error(
      items,
      "Could not find stream '#{name}' to render data in. Will set as regular assign instead"
    )

    socket
    |> assign_generic(name, items)
  end

  defmacro live_aliases(aliases, path, live_view, action \\ nil, opts \\ []) do
    quote bind_quoted: binding() do
      for alt <- aliases do
        live(String.replace(path, ":alias", alt), live_view, action, opts)
      end
    end
  end

  @doc """
  Checks if the socket is connected.

  ## Examples

      iex> socket_connected?(%{socket_connected?: true})
      true

      iex> socket_connected?(%{socket_connected?: false})
      false

      iex> socket_connected?(%{__context__: %{socket_connected?: true}})
      true

      iex> socket_connected?(%Phoenix.LiveView.Socket{transport_pid: 1})
      true

      iex> socket_connected?(%Phoenix.LiveView.Socket{transport_pid: nil})
      false
  """
  def socket_connected?(%{socket_connected?: bool}) do
    bool || false
  end

  def socket_connected?(%{__context__: %{socket_connected?: bool}}) do
    bool || false
  end

  def socket_connected?(%{assigns: %{__context__: %{socket_connected?: bool}}}) do
    bool || false
  end

  def socket_connected?(%struct{} = socket) when struct == Phoenix.LiveView.Socket do
    maybe_apply(Phoenix.LiveView, :connected?, [socket], fallback_return: false)
  end

  def socket_connected?(other) do
    warn(Types.typeof(other), "Unable to find Socket or :socket_connected? info in")
    false
  end

  def user_socket_connected?(socket_or_assigns) do
    socket_connected?(socket_or_assigns) && not is_nil(current_user_id(socket_or_assigns))

    # ^ since LV tests can connect to the socket, we sometimes want to reproduce what we do in the browser and not connect when logged out
  end

  def filename_for_module_template(module) do
    module
    |> Module.split()
    |> List.last()
    |> Macro.underscore()
  end

  def assigns(
        %Phoenix.LiveView.Socket{assigns: %Phoenix.LiveView.Socket.AssignsNotInSocket{}} = _socket
      ),
      do: %{}

  def assigns(%Phoenix.LiveView.Socket{assigns: %{} = assigns} = _socket), do: assigns
  def assigns(%{assigns: %{} = assigns}) when assigns != %{}, do: assigns
  def assigns(%{} = assigns), do: assigns

  def assigns(opts) when is_list(opts) do
    if Keyword.keyword?(opts), do: opts |> Map.new() |> assigns(), else: %{}
  end

  def assigns(_), do: %{}

  @doc """
  A component's declared props/attrs (`[%{name:, opts:}]`, `opts` carrying `:default`),
  regardless of HOW it declares them — unioning every source, each read its native way:

    * still-Surface `prop` → `Surface.API.get_props/1`
    * plain Phoenix `attr` → `__components__/0` (LiveView-native)
    * `surf_live_attr` `live_attr` (the cases `attr` can't express: live-component / internal defaults) → `SurfLiveAttr.live_attrs/1`

  `live_attr` wins on a name clash. `fun` is the component function whose attrs to read
  (defaults to `:render`). A module uses one declaration style, so sources don't overlap.
  """
  def component_attrs(module, fun \\ :render) do
    from_surface =
      case component_type(module) do
        t when t in [Surface.Component, Surface.LiveComponent] ->
          # Surface `prop` AND `data` (converted components fold their data-style state into `live_attr internal:` / `attr`, covered by the branches below)
          (Surface.API.get_props(module) |> Enum.map(&Map.drop(&1, [:opts_ast, :func, :line]))) ++
            component_data(module)

        _ ->
          []
      end

    from_attr =
      if function_exported?(module, :__components__, 0) do
        module.__components__()
        |> Map.get(fun, %{})
        |> Map.get(:attrs, [])
        |> Enum.map(&Map.take(&1, [:name, :type, :opts]))
      else
        []
      end

    from_live_attr =
      (SurfLiveAttr.live_attrs(module) || []) |> Enum.map(&Map.take(&1, [:name, :type, :opts]))

    Enum.uniq_by(from_surface ++ from_live_attr ++ from_attr, & &1.name)
  end

  def component_default_assigns(module) do
    for %{name: name, opts: opts} <- component_attrs(module),
        Keyword.has_key?(opts, :default) do
      {name, opts[:default]}
    end
  end

  def component_data(module) do
    module_attribute_values(module, :data)
  end

  # def component_props(module) do
  #   module_attribute_values(module, :prop)
  # end

  defp module_attribute_values(module, key) do
    apply(module, :__info__, [:attributes])
    |> Keyword.get_values(key)
    |> Enum.flat_map(& &1)
  end

  @doc """
  Generates a deterministic DOM ID based on component type, object ID, context, and parent ID.

  ## Parameters
  - component_type: The type or name of the component
  - object_id: The ID of the object being displayed
  - context: The context where the component is displayed (optional)
  - parent_id: The ID of the parent component (optional)

  ## Returns
  A string with format: component_type_parent_id_context_object_id

  ## Examples

      iex> deterministic_dom_id("dropdown", "user789")
      "dropdown_user789"

      iex> deterministic_dom_id("modal", "post123", "feed", "container456")
      "modal_container456_feed_post123"
  """
  def deterministic_dom_id(component_type, object, context \\ nil, parent_id \\ nil) do
    # strings, atoms (e.g. module names) and numbers (e.g. an `order`) are used as they are: `id/1` gives a string back unchanged, and doesn't take atoms or numbers (it would log a debug for each)
    object_id =
      if is_binary(object) or is_atom(object) or is_number(object) do
        object
      else
        case id(object) do
          nil -> :erlang.phash2(object, 1_000_000)
          id -> id
        end
      end

    [component_type, parent_id, context, object_id]
    # |> Enum.filter(&(&1 != nil and &1 != ""))
    # |> Enum.map(&to_string/1)
    # |> Enum.join("_")
    # `Text.slug/2` only keeps binaries from a list, so atom/number parts (eg. `form_input_name: :provider`) would be dropped and sibling components would get the same id
    |> Enum.map(fn
      part when is_atom(part) and not is_nil(part) -> Atom.to_string(part)
      part when is_number(part) -> to_string(part)
      part -> part
    end)
    |> Text.slug(joiner: "_", lowercase?: false, truncate: false)
  end

  @doc """
  Generates a random DOM ID.

  DEPRECATED: Use deterministic_dom_id/4 instead for consistent IDs across renders.
  """
  def random_dom_id do
    warn("random_dom_id() is deprecated, use deterministic_dom_id() instead")
    "random-#{Text.unique_integer()}"
  end

  @doc """
  Creates a JS command to click all elements matching the specified data-id within a container.

  ## Parameters

  * `container_selector` - CSS selector for the container element
  * `selector` - The type of element or CSS selector to match (defaults to "a")

  ## Example

      click_elements_with_data_id("#user_list", "a.follow_button")
  """
  def click_elements(container_selector, selector \\ "a") do
    JS.dispatch("click", to: "#{container_selector} #{selector}")
  end

  @doc """
  Creates a JS command to click all elements matching the specified data-id within a container.

  ## Parameters

  * `container_selector` - CSS selector for the container element
  * `data_id` - The value of the data-id attribute to match (eg. "follow")
  * `element_type` - The type of element to match (defaults to "a")

  ## Example

      click_elements_with_data_id("#user_list", "follow", "button")
  """
  def click_with_data_id(container_selector, element_type \\ "a", data_id) do
    JS.dispatch("click", to: "#{container_selector} #{element_type}[data-id=\"#{data_id}\"]")
  end

  @doc """
  Toggles element visibility using LiveView JS when connected, vanilla JS when not.

  ## Options
  Same as `Phoenix.LiveView.JS.toggle/1`:
  - `:to` - DOM selector to toggle. Defaults to the clicked element.

  ## Examples
      <button onclick={js_toggle()}>Toggle self</button>
      <button onclick={js_toggle(to: "#content")}>Toggle content</button>
  """
  def js_toggle(opts \\ []), do: js_hybrid_action(JS.toggle(opts), "toggle('hidden')", opts)

  @doc """
  Shows element using LiveView JS when connected, vanilla JS when not.

  ## Options
  Same as `Phoenix.LiveView.JS.show/1`:
  - `:to` - DOM selector to show. Defaults to the clicked element.

  ## Examples
      <button onclick={js_show()}>Show self</button>
      <button onclick={js_show(to: "#modal")}>Show modal</button>
  """
  def js_show(opts \\ []), do: js_hybrid_action(JS.show(opts), "remove('hidden')", opts)

  @doc """
  Hides element using LiveView JS when connected, vanilla JS when not.

  ## Options
  Same as `Phoenix.LiveView.JS.hide/1`:
  - `:to` - DOM selector to hide. Defaults to the clicked element.

  ## Examples
      <button onclick={js_hide()}>Hide self</button>
      <button onclick={js_hide(to: "#error")}>Hide error</button>
  """
  def js_hide(opts \\ []), do: js_hybrid_action(JS.hide(opts), "add('hidden')", opts)

  @doc """
  Moves the focus to `target` inside the element with this `id`, unless it is on a link or button there already.

  For the `phx-mounted` of what takes the place of a button once it is pressed: losing that button would leave keyboard and screen reader users at the top of the page.

  ## Examples

      iex> js_take_focus("steps", "[data-id=next]") == Phoenix.LiveView.JS.focus(to: "#steps:not(:has(a:focus, button:focus)) [data-id=next]")
      true
  """
  def js_take_focus(id, target),
    do: JS.focus(to: "##{id}:not(:has(a:focus, button:focus)) #{target}")

  @doc """
  Combines LiveView JS and vanilla JS into a hybrid command that works whether the socket is connected or not.

  Takes a LiveView JS command and vanilla JS action with options, then creates a hybrid function call.

  ## Parameters
  - `lv_js` - A Phoenix.LiveView.JS command
  - `vanilla_js` - A string representing the vanilla JS action (e.g., "toggle('hidden')")
  - `opts` - Options including `:to` selector

  """
  def js_hybrid_action(lv_js, vanilla_js, opts) do
    js_hybrid(lv_js, js_vanilla_action(vanilla_js, opts))
  end

  @doc """
  Creates a JavaScript function call that executes LiveView JS when connected, vanilla JS when not.

  Escapes quotes in both JS strings and wraps them in a JS_exec.call() function.

  ## Parameters
  - `lv_js` - A Phoenix.LiveView.JS command or encoded string
  - `vanilla_js` - A vanilla JavaScript string

  """
  def js_hybrid(lv_js, vanilla_js) do
    # Get the raw JSON without HTML escaping
    lv_js =
      case lv_js do
        %Phoenix.LiveView.JS{ops: ops} ->
          # Directly encode the ops without HTML escaping
          Phoenix.json_library().encode!(ops)

        _ ->
          # Already a string? use as-is
          to_string(lv_js)
      end
      |> Base.encode64()

    vanilla_js = Base.encode64(vanilla_js)

    "JS_exec.call(this, \"#{lv_js}\", \"#{vanilla_js}\")"
  end

  @doc """
  Generates vanilla JavaScript for DOM manipulation with optional selector targeting.

  Creates JavaScript that either operates on the current element (`this`) or targets elements via querySelector.

  ## Parameters
  - `action` - The classList action to perform (e.g., "toggle('hidden')", "add('active')")
  - `opts` - Options including `:to` for element selector

  ## Examples

      iex> js_vanilla_action("toggle('hidden')", [])
      "this.classList.toggle('hidden')"

      iex> js_vanilla_action("add('active')", to: "#button")
      "document.querySelectorAll('#button').forEach(el => el.classList.add('active'))"

      iex> js_vanilla_action("remove('disabled')", to: ".form-input")
      "document.querySelectorAll('.form-input').forEach(el => el.classList.remove('disabled'))"

  """
  def js_vanilla_action(action, opts) do
    case opts[:to] do
      nil -> "this.classList.#{action}"
      selector -> "document.querySelectorAll('#{selector}').forEach(el => el.classList.#{action})"
    end
  end

  @doc """
  Updates the Phoenix endpoint's `:url` config at runtime and restarts the endpoint.
  Accepts a keyword list, domain, or full URL.

  ## Examples

      iex> update_endpoint_url([host: "newdomain.com", port: 443, scheme: "https"])
      :ok

      iex> update_endpoint_url("localhost")
      :ok

      iex> update_endpoint_url("https://example.com:443")
      :ok

      iex> update_endpoint_url("example.com")
      :ok

  Optionally, you can pass a different endpoint or supervisor:

      iex> update_endpoint_url([host: "foo"], Bonfire.Web.Endpoint, Bonfire.Supervisor)
      :ok
  """
  def update_endpoint_url(
        url_or_opts,
        endpoint \\ Bonfire.Web.Endpoint
      ) do
    otp_app = :bonfire

    url_opts =
      cond do
        is_list(url_or_opts) ->
          url_or_opts

        is_binary(url_or_opts) ->
          parse_url_opts(url_or_opts)

        true ->
          raise ArgumentError,
                "Invalid argument for update_endpoint_url/3: #{inspect(url_or_opts)}"
      end

    current = Bonfire.Common.Config.get([otp_app, endpoint, :url], [])
    new_config = Keyword.merge(current, url_opts)
    :ok = Bonfire.Common.Config.put([otp_app, endpoint, :url], new_config)
    :ok = Bonfire.Common.Config.put([otp_app, :host], new_config[:host])

    # Use Phoenix's config_change for hot reload with correct keyword list format
    Bonfire.Common.Config.app_module().config_change(
      [{endpoint, [url: new_config]}],
      [{endpoint, [url: current]}],
      []
    )
  end

  defp parse_url_opts(url) when is_binary(url) do
    cond do
      String.starts_with?(url, ["http://", "https://"]) ->
        uri = URI.parse(url)
        opts = [host: uri.host]
        opts = if uri.port, do: Keyword.put(opts, :port, uri.port), else: opts
        opts = if uri.scheme, do: Keyword.put(opts, :scheme, uri.scheme), else: opts
        opts

      true ->
        # treat as domain only
        [host: url]
    end
  end
end
