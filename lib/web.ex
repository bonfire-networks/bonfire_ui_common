defmodule Bonfire.UI.Common.Web do
  @moduledoc false

  use Bonfire.Common.Config
  use Bonfire.Common.Localise
  import Untangle
  # alias Bonfire.Common.Utils

  def static_paths,
    do:
      Bonfire.Common.Config.get(
        [Bonfire.UI.Common.Web, :static_paths],
        ~w(public assets css fonts images js pwa pwabuilder-sw.js robots.txt cache_manifest.json source.tar.gz index.html favicon.ico),
        name: l("Static paths"),
        description: l("Where the server can find static assets")
      )

  def verified_routes do
    # TODO: fix this occasional compilation error during dev which gets in the way of using verified routes painlessly: `(UndefinedFunctionError) function Bonfire.Web.Router.__verify_route__/1 is undefined (module Bonfire.Web.Router is not available`
    # if Code.ensure_loaded?(Bonfire.Web.Endpoint) and Code.ensure_loaded?(Bonfire.Web.Router) do
    #   # IO.warn("Enabling...")
    #   quote do
    #     #  use Phoenix.VerifiedRoutes,
    #     #    endpoint: Bonfire.Web.Endpoint,
    #     #    router: Bonfire.Web.Router,
    #     #    statics: Bonfire.UI.Common.Web.static_paths() ++ ["data"]

    #     # NOTE: the above is the official way to use VerifiedRoutes but `path` conflicts with our existing reverse routing helper
    #     Phoenix.VerifiedRoutes.__using__(__MODULE__,
    #       endpoint: Bonfire.Web.Endpoint,
    #       router: Bonfire.Web.Router,
    #       statics: Bonfire.UI.Common.Web.static_paths() ++ ["data"]
    #     )

    #     import Phoenix.VerifiedRoutes, except: [path: 2, path: 3]
    #   end
    # else
    # IO.warn("Disabling...")
    quote do
      # fallback for when router and/or endpoint are not available
      defmacro sigil_p({:<<>>, _meta, _segments} = route, extra) do
        quote do
          Phoenix.VerifiedRoutes.unverified_path(%URI{}, nil, unquote(route), unquote(extra))
        end
      end
    end

    # end
  end

  def controller(_caller, opts \\ []) do
    {namespace, opts} =
      Keyword.pop_lazy(opts, :namespace, fn ->
        Bonfire.Common.Config.get(:default_web_namespace, Bonfire.UI.Common)
      end)

    opts =
      opts
      |> Keyword.put_new(:formats, html: "View", json: "View")
      |> Keyword.put_new(:layouts, html: quote(do: unquote(namespace).LayoutView))

    quote do
      @moduledoc false
      use Phoenix.Controller, unquote(opts)
      import Plug.Conn
      import Phoenix.LiveView.Controller, except: [live_render: 2, live_render: 3]
      # renders as HTML whatever format the request negotiated
      import Bonfire.UI.Common.Plugs.LiveViewFormat, only: [live_render: 2, live_render: 3]
      import Phoenix.Component, only: [to_form: 1, to_form: 2]
      import Bonfire.UI.Common, only: [render_inline: 2]

      alias Bonfire.UI.Common.Plugs.MustBeGuest
      alias Bonfire.UI.Common.Plugs.MustLogIn

      plug :check_controller_enabled
      plug :assign_conn_context

      # Define the plug function that logs the module name
      def check_controller_enabled(conn, _opts) do
        if Bonfire.Common.Extend.module_enabled?(__MODULE__, conn) do
          conn
        else
          raise "Sorry, this feature is currently disabled."
        end
      end

      def assign_conn_context(conn, _opts) do
        conn
        |> Plug.Conn.assign(:current_url, Plug.Conn.request_url(conn))
        |> Plug.Conn.assign(:current_params, conn.params)
      end

      unquote(live_view_basic_helpers())
    end
  end

  def rate_limit_reached(conn, retry_after, _opts) do
    use Bonfire.Common.Localise

    # Check for special response handling (e.g., for login to prevent credential stuffing hints)
    cond do
      conn.path_info == ["login"] ->
        Untangle.warn(
          "Rate limit reached on login, sending generic forbidden response to avoid credential stuffing hints"
        )

        conn
        |> Plug.Conn.send_resp(403, "Forbidden")
        |> Plug.Conn.halt()

      true ->
        conn
        |> Plug.Conn.put_status(:too_many_requests)
        |> Plug.Conn.put_resp_header("retry-after", Integer.to_string(div(retry_after, 1000)))
        |> Plug.Conn.send_resp(429, l("Too many requests, please try again later."))
        |> Plug.Conn.halt()
    end
  end

  def layout(_caller, opts \\ []) do
    opts =
      opts
      |> Keyword.put_new(:namespace, Bonfire.UI.Common.Web)
      |> Keyword.put_new(:root, "lib")

    # |> maybe_put_layout(:app)
    # |> IO.inspect(label: "layoutzzz")

    quote do
      @moduledoc false

      # use Phoenix.View, unquote(opts)
      #  TODO: switch away from deprecated Phoenix.View?
      use Phoenix.Component

      # Import convenience functions from controllers
      import Phoenix.Controller,
        only: [view_module: 1, view_template: 1, get_csrf_token: 0]

      # Include shared imports and aliases for views
      # import Surface
      unquote(live_view_helpers())
    end
  end

  def view(_caller, opts \\ []) do
    opts =
      opts
      |> Keyword.put_new(:namespace, Bonfire.UI.Common.Web)
      |> Keyword.put_new(:root, "lib")

    # |> maybe_put_layout(:app)

    quote do
      @moduledoc false

      use Phoenix.View, unquote(opts)
      # use Phoenix.Component # TODO: switch away from deprecated Phoenix.View?

      # Import convenience functions from controllers
      import Phoenix.Controller,
        only: [view_module: 1, view_template: 1, get_csrf_token: 0]

      # Include shared imports and aliases for views
      import Surface
      use Surface.View, unquote(opts)

      # to support Surface components in the app layout and in non-LiveViews ^ - FIXME: not compatible with phx 1.7?

      unquote(live_view_helpers())
    end
  end

  # defp maybe_put_layout(opts, file) do
  #   Keyword.put_new(
  #     opts,
  #     :layout,
  #     {Bonfire.Common.Config.get(
  #        :default_layout_module,
  #        Bonfire.UI.Common.LayoutView
  #      ), file}
  #   )
  # end

  def live_view(_caller, opts \\ []) do
    # IO.inspect(live_view: opts)
    # maybe_put_layout(opts, :live)
    opts =
      Keyword.put_new(
        opts,
        :layout,
        {Bonfire.UI.Common.LayoutLive, :live}
      )

    quote do
      @moduledoc false

      # use Bonfire.UI.Common.ComponentRenderHandler
      use Phoenix.LiveView, unquote(opts)

      # TODO: can we use https://hexdocs.pm/phoenix_live_view/Phoenix.LiveView.html#attach_hook/4 instead?
      # NOTE: registered BEFORE __render_before_compile__ so the default render/1
      # (delegating to render_template/1) exists when the render override wraps it
      # embed the colocated template at BEFORE_COMPILE (like Surface did):
      # module-body imports/aliases must be in scope for the template
      @before_compile {Bonfire.UI.Common.Web, :__main_template_embed_before_compile__}
      @before_compile {Bonfire.UI.Common.Web, :__main_template_render_before_compile__}
      @before_compile {Bonfire.UI.Common.Web, :__live_mount_before_compile__}
      @before_compile {Bonfire.UI.Common.Web, :__handle_params_before_compile__}
      @before_compile {Bonfire.UI.Common.Web, :__handle_info_before_compile__}
      @before_compile {Bonfire.UI.Common.Web, :__handle_event_before_compile__}
      @before_compile {Bonfire.UI.Common.Web, :__render_before_compile__}
      @after_compile {Bonfire.UI.Common.Web, :__render_after_compile__}
      @before_compile {Bonfire.UI.Common.Web, :__live_terminate_before_compile__}

      # AFTER the hooks above (FIFO): its default-assignment wraps outermost
      use SurfLiveAttr

      unquote(live_view_helpers())

      alias Bonfire.UI.Common.LivePlugs

      template_name = Bonfire.UI.Common.filename_for_module_template(__ENV__.module)

      # NOTE: qualified so mjml/text keep their own engines (SurfContext's embed_templates is heex-only)
      Phoenix.Component.embed_templates("#{template_name}.mjml", suffix: "_mjml")
      Phoenix.Component.embed_templates("#{template_name}.text", suffix: "_text")

      # on_mount(PhoenixProfiler)
    end
  end

  # plain-stack analogue of `surface_live_view_child`: a nested LiveView (live_render'd inside another view), child mount hook instead of the regular mount + handle_params chain, no mjml/text variants
  def live_view_child(_caller, opts \\ []) do
    opts =
      Keyword.put_new(
        opts,
        :layout,
        {Bonfire.UI.Common.LayoutLive, :live}
      )

    quote do
      @moduledoc false

      use Phoenix.LiveView, unquote(opts)

      @before_compile {Bonfire.UI.Common.Web, :__main_template_embed_before_compile__}
      @before_compile {Bonfire.UI.Common.Web, :__main_template_render_before_compile__}
      @before_compile {Bonfire.UI.Common.Web, :__live_view_child_mount_before_compile__}
      @before_compile {Bonfire.UI.Common.Web, :__handle_info_before_compile__}
      @before_compile {Bonfire.UI.Common.Web, :__handle_event_before_compile__}
      @before_compile {Bonfire.UI.Common.Web, :__render_before_compile__}
      @after_compile {Bonfire.UI.Common.Web, :__render_after_compile__}
      @before_compile {Bonfire.UI.Common.Web, :__live_terminate_before_compile__}

      # AFTER the hooks above (FIFO): its default-assignment wraps outermost
      use SurfLiveAttr

      unquote(live_view_helpers())

      alias Bonfire.UI.Common.LivePlugs
    end
  end

  def live_component(_caller, opts \\ []) do
    quote do
      @moduledoc false
      # use Bonfire.UI.Common.ComponentRenderHandler
      use Phoenix.LiveComponent, unquote(opts)

      # NOTE: registered BEFORE __render_before_compile__ (FIFO execution) so the
      # default render/1 exists when the render override wraps it
      # embed the colocated template at BEFORE_COMPILE (like Surface did):
      # module-body imports/aliases must be in scope for the template
      @before_compile {Bonfire.UI.Common.Web, :__main_template_embed_before_compile__}
      @before_compile {Bonfire.UI.Common.Web, :__main_template_render_before_compile__}
      @before_compile {Bonfire.UI.Common.Web, :__live_update_before_compile__}
      @before_compile {Bonfire.UI.Common.Web, :__handle_event_before_compile__}
      @before_compile {Bonfire.UI.Common.Web, :__render_before_compile__}
      @after_compile {Bonfire.UI.Common.Web, :__render_after_compile__}

      # AFTER the hooks above (FIFO): live_attr defaults complete assigns
      # before Bonfire's update/mount wrappers and the module's own callbacks run
      use SurfLiveAttr

      unquote(live_view_helpers())

      template_name = Bonfire.UI.Common.filename_for_module_template(__ENV__.module)

      # NOTE: qualified so mjml/text keep their own engines (SurfContext's embed_templates is heex-only)
      Phoenix.Component.embed_templates("#{template_name}.mjml", suffix: "_mjml")
      Phoenix.Component.embed_templates("#{template_name}.text", suffix: "_text")

      # unquote(source_inspector())
    end
  end

  def function_component(_caller, _opts \\ []) do
    quote do
      @moduledoc false
      # , unquote(Bonfire.UI.Common.Web.take_components_opts(opts))
      use Phoenix.Component

      # embed the colocated template at BEFORE_COMPILE (like Surface did):
      # module-body imports/aliases must be in scope for the template
      @before_compile {Bonfire.UI.Common.Web, :__main_template_embed_before_compile__}
      @before_compile {Bonfire.UI.Common.Web, :__main_template_render_before_compile__}

      # AFTER the render hook (FIFO): the internal-defaults render wrapper
      # must find the render/1 that hook defines for sface-colocated modules
      use SurfLiveAttr

      unquote(live_view_helpers())

      template_name = Bonfire.UI.Common.filename_for_module_template(__ENV__.module)

      # NOTE: qualified so mjml/text keep their own engines (SurfContext's embed_templates is heex-only)
      Phoenix.Component.embed_templates("#{template_name}.mjml", suffix: "_mjml")
      Phoenix.Component.embed_templates("#{template_name}.text", suffix: "_text")

      # unquote(source_inspector())
    end
  end

  @doc false
  # Embeds the colocated main `.heex` template (the plain-LV convention, replacing Surface's colocated `.sface`) through SurfContext's engine (so its component call sites thread context) and exposes it as `render_template/1`, the analogue of Surface's `render_sface/1`, enabling the derived-assigns-in-render pattern:
  #     def render(assigns), do: assigns |> assign(...) |> render_template()
  defmacro __main_template_embed_before_compile__(_env) do
    main_template_embed()
  end

  def main_template_embed do
    # NOTE: recomputes the template name rather than referencing the outer quote's `template_name` var (vars don't unify across separate quotes)
    quote do
      main_template_name = Bonfire.UI.Common.filename_for_module_template(__ENV__.module)

      # compile_all returns [{name, path}] for the templates it just compiled
      # (and defined as functions — so the name atom already exists).
      # NOTE: the pattern must be EXTENSION-LESS — Phoenix.Template.find_all
      # appends ".{engine extensions}" itself ("name.heex" would look for
      # name.heex.heex and silently match nothing)
      case SurfContext.Component.embed_templates(main_template_name) do
        [{template_fun, _path} | _] ->
          @__main_template_fun__ String.to_existing_atom(template_fun)
          def render_template(assigns), do: apply(__MODULE__, @__main_template_fun__, [assigns])

        [] ->
          nil
      end
    end
  end

  @doc false
  # If the module has a colocated main template but defines no render/1,
  # default to rendering the template (mirrors Surface's sface convention).
  defmacro __main_template_render_before_compile__(env) do
    if Module.defines?(env.module, {:render_template, 1}) and
         not Module.defines?(env.module, {:render, 1}) do
      quote do
        def render(assigns), do: render_template(assigns)
      end
    end
  end

  def take_components_opts(opts) do
    if Keyword.keyword?(opts), do: Keyword.take(opts, [:global_prefixes]), else: Keyword.new()
  end

  def live_handler(_caller, _opts \\ []) do
    quote do
      import Phoenix.LiveView
      import Phoenix.Component
      alias Bonfire.UI.Common.ComponentID
      alias Phoenix.LiveView.JS

      @before_compile {Bonfire.UI.Common.Web, :__guest_allowed_events_before_compile__}

      unquote(view_helpers())
    end
  end

  # def source_inspector() do
  #   quote do
  #     require SourceInspector
  #     # mark the component as inspectable
  #     SourceInspector.debuggable()
  #   end
  # end

  def live_plug(_caller, _opts \\ []) do
    quote do
      unquote(common_helpers())

      import Phoenix.LiveView
      import Phoenix.Component
    end
  end

  def plug(_caller, _opts \\ []) do
    quote do
      unquote(common_helpers())

      import Plug.Conn
      import Phoenix.Controller
    end
  end

  def router(_caller, opts \\ []) do
    quote do
      use Phoenix.Router, unquote(opts)
      unquote(common_helpers())

      import Plug.Conn
      import Phoenix.Controller
      import Phoenix.LiveView.Router

      # unquote(Bonfire.Common.Extend.quoted_use_if_enabled(Thesis.Router))
    end
  end

  def channel(_caller, opts \\ []) do
    quote do
      use Phoenix.Channel, unquote(opts)
      import Untangle
    end
  end

  defp common_helpers do
    quote do
      use Bonfire.UI.Common

      # localisation
      use Gettext, backend: Bonfire.Common.Localise.Gettext
      import Bonfire.Common.Localise.Gettext.Helpers

      # deprecated: Phoenix's Helpers
      alias Bonfire.Web.Router.Helpers, as: Routes

      # use instead: Bonfire's voodoo routing, eg: `path(Bonfire.UI.Social.FeedsLive):
      import Bonfire.Common.URIs

      use Bonfire.Common.Settings
      use Bonfire.Common.Config
      import Config, only: [repo: 0]

      import Bonfire.Common.Extend

      import Untangle
      import Bonfire.UI.Common.ErrorHelpers
    end
  end

  defp basic_view_helpers do
    quote do
      unquote(common_helpers())

      # Use all HTML functionality (forms, tags, etc)
      import Phoenix.HTML
      import Phoenix.HTML.Form
      # the classic form-builder helpers (select/4, label/4, text_input/3, …)
      # still used by not-yet-ejected Surface/HEEx templates during the
      # migration; except label/1, which is CoreComponents' <.label> component
      import PhoenixHTMLHelpers.Form, except: [label: 1]
      #  for csrf
      import PhoenixHTMLHelpers.Tag
      # use PhoenixHTMLHelpers

      # unquote(Bonfire.Common.Extend.quoted_use_if_enabled(Thesis.View, [], Bonfire.PublisherThesis.ContentAreas))

      import Bonfire.Common.Modularity.DeclareHelpers

      unquote(verified_routes())
    end
  end

  defp view_helpers do
    quote do
      unquote(basic_view_helpers())

      # Import basic rendering functionality (render, render_layout, etc)
      # import Phoenix.View

      # unquote(Bonfire.Common.Extend.quoted_use_if_enabled(Thesis.View, [], Bonfire.PublisherThesis.ContentAreas))
    end
  end

  # app-level component aliases shared by the Surface path (surface_helpers)
  # and the plain path (live_view_helpers) — a single source so ejected
  # modules keep the same ambient names as their Surface originals
  defp component_aliases do
    quote do
      alias Bonfire.UI.Common.LazyImage
      alias Bonfire.UI.Common.LinkLive
      alias Bonfire.UI.Common.LinkPatchLive
      alias Bonfire.UI.Common.DropdownLive, as: Dropdown
      alias Bonfire.UI.Common.C

      alias Iconify.Icon
      # icon_name/1 etc. are macros
      require Iconify.Icon
    end
  end

  def live_view_helpers do
    quote do
      unquote(live_view_basic_helpers())

      # Form helpers themselves come from basic_view_helpers (imported there so the Surface path gets them too, with label/1 excluded for <.label>)
      import PhoenixHTMLHelpers.Link
      import PhoenixHTMLHelpers.Tag
      import PhoenixHTMLHelpers.Format

      # Import component helpers
      import Phoenix.Component

      # same app-level aliases the Surface path provides, so EJECTED modules
      # (now on this plain path) that reference them in compile-time body code
      # — e.g. `attr default: Icon.icon_name(...)` — still resolve
      unquote(component_aliases())

      # context threading for plain-LV templates (~H + embed_templates);
      # Surface components are unaffected (they use surface_helpers →
      # live_view_basic_helpers, and compile ~F via Surface's own compiler)
      use SurfContext
    end
  end

  defp live_view_basic_helpers do
    quote do
      unquote(view_helpers())

      # import Phoenix.Component
      import Bonfire.UI.Common.CoreComponents
      import Bonfire.UI.Common.DesignSystem

      alias Bonfire.UI.Common.ComponentID

      alias Phoenix.LiveView.JS

      # Import Surface if any dep is using it
      Bonfire.Common.Extend.quoted_import_if_enabled(Surface)
    end
  end

  # defp __more_templates_before_compile__(env) do
  #   template_name = Bonfire.UI.Common.template_name_for_module_template(env)

  #   embed_templates("#{template_name}.mjml", suffix: "_mjml")
  #   embed_templates("#{template_name}.text", suffix: "_text")
  # end

  # TODO: similar as the below for update_many and handle_progress

  defmacro __live_mount_before_compile__(env) do
    live_mount_before_compile(env)
  end

  defmacro __live_view_child_mount_before_compile__(env) do
    live_mount_before_compile(env)
  end

  defp live_mount_before_compile(env) do
    if Module.defines?(env.module, {:mount, 3}) do
      quote do
        defoverridable mount: 3

        def mount(params, session, socket) do
          import Bonfire.UI.Common.Timing

          if socket.assigns[:__loading_screen__] ||
               socket.assigns[:__context__][:__loading_screen__] do
            {:ok, socket}
          else
            time_section_accumulate "mount_#{unquote(env.module)}" do
              undead_mount(socket, fn ->
                super(params, session, socket)
              end)
            end
          end
        end
      end
    end
  end

  defmacro __live_terminate_before_compile__(env) do
    live_terminate_before_compile(env)
  end

  defp live_terminate_before_compile(env) do
    if not Module.defines?(env.module, {:terminate, 2}) do
      quote do
        # define a default terminate/2 to log errors if none is defined in the module
        def terminate(:normal, _socket) do
          :ok
        end

        def terminate(:shutdown, _socket) do
          :ok
        end

        def terminate({:shutdown, :closed}, _socket) do
          :ok
        end

        def terminate({:shutdown, :left}, _socket) do
          :ok
        end

        # graceful terminations triggered by navigation (not errors)
        def terminate({:shutdown, {:live_redirect, _}}, _socket) do
          :ok
        end

        def terminate({:shutdown, {:live_patch, _}}, _socket) do
          :ok
        end

        def terminate(reason, _socket) do
          error(reason, "LiveView exiting: terminating #{__MODULE__} #{inspect(self())}")
          :ok
        end
      end
    end
  end

  defmacro __handle_params_before_compile__(env) do
    handle_params_before_compile(env)
  end

  defp handle_params_before_compile(env) do
    if Module.defines?(env.module, {:handle_params, 3}) do
      quote do
        defoverridable handle_params: 3

        def handle_params(params, uri, socket) do
          if socket.assigns[:__loading_screen__] do
            {:noreply, socket}
          else
            Bonfire.UI.Common.LiveHandlers.handle_params(
              params,
              uri,
              socket,
              __MODULE__,
              fn params, uri, socket ->
                super(params, uri, socket)
              end
            )
          end
        end
      end
    else
      quote do
        def handle_params(params, uri, socket) do
          if socket.assigns[:__loading_screen__] do
            {:noreply, socket}
          else
            Bonfire.UI.Common.LiveHandlers.handle_params(params, uri, socket, __MODULE__)
          end
        end
      end
    end
  end

  defmacro __handle_info_before_compile__(env) do
    handle_info_before_compile(env)
  end

  defp handle_info_before_compile(env) do
    if Module.defines?(env.module, {:handle_info, 2}) do
      quote do
        defoverridable handle_info: 2

        def handle_info(msg, socket) do
          Bonfire.UI.Common.LiveHandlers.handle_info(msg, socket, __MODULE__, fn msg, socket ->
            super(msg, socket)
          end)
        end
      end
    else
      quote do
        def handle_info(msg, socket) do
          Bonfire.UI.Common.LiveHandlers.handle_info(msg, socket, __MODULE__)
        end
      end
    end
  end

  # Compiles the module's `@guest_allowed_events` (the events a visitor with no session may send) into `__guest_allowed_events__/0`, which the event funnel checks.
  defmacro __guest_allowed_events_before_compile__(env) do
    guest_allowed_events_before_compile(env)
  end

  defp guest_allowed_events_before_compile(env) do
    if Module.defines?(env.module, {:__guest_allowed_events__, 0}) do
      nil
    else
      events = List.wrap(Module.get_attribute(env.module, :guest_allowed_events))

      quote do
        @doc false
        def __guest_allowed_events__, do: unquote(events)
      end
    end
  end

  defmacro __handle_event_before_compile__(env) do
    quote do
      unquote(guest_allowed_events_before_compile(env))
      unquote(handle_event_before_compile(env))
    end
  end

  defp handle_event_before_compile(env) do
    if Module.defines?(env.module, {:handle_event, 3}) do
      quote do
        defoverridable handle_event: 3

        def handle_event(event, params, socket) do
          Bonfire.UI.Common.LiveHandlers.handle_event(event, params, socket, __MODULE__, fn event,
                                                                                            params,
                                                                                            socket ->
            super(event, params, socket)
          end)
        end
      end
    else
      quote do
        def handle_event(event, params, socket) do
          Bonfire.UI.Common.LiveHandlers.handle_event(event, params, socket, __MODULE__)
        end
      end
    end
  end

  defmacro __live_update_before_compile__(env) do
    live_update_before_compile(env)
  end

  defp live_update_before_compile(env) do
    if Module.defines?(env.module, {:update, 2}) do
      quote do
        defoverridable update: 2

        def update(assigns, socket) do
          import Bonfire.UI.Common.Timing

          time_section_accumulate "update_#{unquote(env.module)}" do
            undead_update(socket, fn ->
              super(
                Bonfire.UI.Common.Web.apply_surface_prop_defaults(__MODULE__, assigns, socket),
                socket
              )
            end)
          end
        end
      end
    end
  end

  defmacro __render_before_compile__(env) do
    if Module.defines?(env.module, {:render, 1}) do
      # This one runs before Phoenix has generated the render/1 function
      render_override(env)
    end
  end

  defmacro __render_after_compile__(_env, _bytecode) do
    # This one runs after Phoenix has generated the render/1 function
    quote do
      # nothing 
    end
  end

  # Callee shim for the migration: Surface injects a component's `prop` defaults at the CALL SITE (in the caller's `~F`). A CONVERTED (plain HEEx) caller that invokes a still-Surface `:stateless_component` via `<Mod.render …>` skips that injection, so an omitted defaulted prop would hit `@prop` → KeyError. Fill the component's own declared defaults here so it's self-sufficient regardless of caller. `put_new` makes it a no-op when a Surface caller already injected them.
  def apply_surface_prop_defaults(module, assigns) do
    if function_exported?(module, :__props__, 0) do
      # Surface keeps EVERY declared prop in assigns (nil when neither passed nor defaulted), so `@prop` never KeyErrors. Phoenix doesn't, so a plain `.render` from a converted caller must fill every prop with its default, nil included (`opts[:default]` is nil when there's no `default:`).
      Enum.reduce(module.__props__(), assigns, fn %{name: name, opts: opts}, acc ->
        Map.put_new(acc, name, opts[:default])
      end)
    else
      assigns
    end
  end

  # Stateful analogue of the callee shim, applied in the `update/2` wrapper (see
  # `live_update_before_compile/1`). For a Surface `LiveComponent`, prop defaults
  # are injected at the CALL SITE too — its `mount` assigns only DATA defaults and
  # its `update` wrapper only threads private/context assigns (see
  # deps/surface/lib/surface/live_component.ex). A CONVERTED plain-HEEx caller
  # (`<.live_component module={M} id={..}>`) skips that, so a component whose
  # custom `update/2` ROUTES on a defaulted prop (e.g. FeedLive on `feed`/`loading`)
  # hits a clause that never re-assigns the incoming assigns — dropping even the
  # framework `id` — and its template then hits `@id` → KeyError.
  #
  # Fill a prop's default only when it's absent from BOTH the incoming assigns AND
  # the socket: Surface injects defaults once (at the initial render call site) and
  # they persist, so re-filling on every `update` would clobber `send_update`/
  # `send_self` PARTIAL assigns (which rely on props being absent to match later
  # `update` clauses). Checking the socket reproduces the "inject once, then persist"
  # semantics precisely.
  def apply_surface_prop_defaults(module, assigns, %{assigns: existing}) do
    if function_exported?(module, :__props__, 0) do
      Enum.reduce(module.__props__(), assigns, fn %{name: name, opts: opts}, acc ->
        if Map.has_key?(acc, name) or Map.has_key?(existing, name) do
          acc
        else
          Map.put(acc, name, opts[:default])
        end
      end)
    else
      assigns
    end
  end

  def apply_surface_prop_defaults(_module, assigns, _socket), do: assigns

  # Wraps a Surface component's render/1 with `apply_surface_prop_defaults`.
  # MUST be registered as its OWN `@before_compile` AFTER `use Surface.*` in the
  # component macros: @before_compile hooks run FIFO, and Surface GENERATES the
  # render/1 of a colocated `.sface` component at its own before_compile — so a
  # hook registered before `use Surface.*` (like __render_before_compile__)
  # sees no render/1 yet and never wraps colocated components (the majority).
  defmacro __surface_prop_defaults_before_compile__(env) do
    if Module.defines?(env.module, {:render, 1}) do
      quote do
        defoverridable render: 1

        def render(assigns) do
          super(Bonfire.UI.Common.Web.apply_surface_prop_defaults(__MODULE__, assigns))
        end
      end
    end
  end

  @doc false
  # A new `id` gives a new hash, so what is below has to see the context as changed.
  def put_tree_hash(%{__changed__: %{id: _}} = assigns, context),
    do: Phoenix.Component.assign(assigns, :__context__, context)

  # Otherwise the hash is the same as in the last render, but `assign/3` can't tell: it is never saved in the socket, so it would mark the context as changed on every render, and every child would be rendered again. A context that did change was already marked by whoever changed it.
  def put_tree_hash(assigns, context), do: Map.put(assigns, :__context__, context)

  defp render_override(env) do
    quote do
      defoverridable render: 1

      def render(assigns) do
        import Bonfire.UI.Common.Timing

        # Track component ancestry as a lightweight hash directly in __context__.
        # Bypasses Surface's Context.put overhead (no iteration/Map.merge).
        context = assigns[:__context__] || %{}
        tree_hash = :erlang.phash2({context[:tree_hash] || 0, unquote(env.module), assigns[:id]})

        # component_tree:
        #       (assigns[:__context__][:component_tree] || []) ++
        #         [__MODULE__],
        # component_id_tree:
        #       (assigns[:__context__][:component_id_tree] || []) ++
        #         List.wrap(assigns[:id])

        assigns =
          Bonfire.UI.Common.Web.put_tree_hash(assigns, Map.put(context, :tree_hash, tree_hash))

        time_section_accumulate "render_#{unquote(env.module)}" do
          undead_render(assigns, fn ->
            case assigns do
              %{__loading_screen__: true} ->
                Bonfire.UI.Common.LoadingScreenLive.render(assigns)

              %{__context__: %{__loading_screen__: true}} ->
                Bonfire.UI.Common.LoadingScreenLive.render(assigns)

              %{__replace_render__with__: _} ->
                Bonfire.UI.Common.ErrorComponentLive.replace(assigns)

              %{__context__: %{current_params: %{"_email_format" => format}}} ->
                mod = unquote(env.module)

                # inside a bare layout, since a row's MJML is a section (`ActivityLive`'s, holding its parts as lines of HTML), which only parses once a layout gives it a document and a body. Bare rather than the layout an email is sent with, whose header would repeat on every row of a feed
                case Bonfire.Common.Utils.maybe_apply(
                       Bonfire.Mailer.Render,
                       :render_templated,
                       [format, mod, assigns, nil, Bonfire.UI.Common.Email.Bare],
                       fallback_return: nil
                     ) do
                  binary when is_binary(binary) and binary != "" ->
                    # binary = if format == "text", do: "<pre>#{binary}</pre>", else: binary

                    # a plain-text email holds the content as written, so it is shown escaped; the HTML email is our own rendered markup
                    content =
                      if format == "text",
                        do: [text: binary, trusted_html: nil],
                        else: [trusted_html: binary, text: nil]

                    Bonfire.UI.Common.Empty.render(
                      Phoenix.Component.assign(
                        assigns,
                        [comment: "email mode"] ++ content
                      )
                    )

                  # ~H"<%= raw binary %>"
                  _ ->
                    super(assigns)
                end

              _ ->
                super(assigns)
            end
          end)
        end
      end
    end
  end

  if Bonfire.Common.Extend.module_enabled?(Surface) do
    def surface_live_view_child(_caller, opts \\ []) do
      opts =
        Keyword.put_new(
          opts,
          :layout,
          {Bonfire.UI.Common.LayoutLive, :live}
        )

      quote do
        @moduledoc false

        # use Bonfire.UI.Common.ComponentRenderHandler
        use Surface.LiveView, unquote(opts)

        @before_compile {Bonfire.UI.Common.Web, :__live_view_child_mount_before_compile__}
        @before_compile {Bonfire.UI.Common.Web, :__handle_info_before_compile__}
        @before_compile {Bonfire.UI.Common.Web, :__handle_event_before_compile__}
        @before_compile {Bonfire.UI.Common.Web, :__render_before_compile__}
        @after_compile {Bonfire.UI.Common.Web, :__render_after_compile__}
        @before_compile {Bonfire.UI.Common.Web, :__live_terminate_before_compile__}

        unquote(surface_helpers())

        alias Bonfire.UI.Common.LivePlugs

        # on_mount(PhoenixProfiler)
      end
    end

    def surface_live_view(_caller, opts \\ []) do
      opts =
        Keyword.put_new(
          opts,
          :layout,
          {Bonfire.UI.Common.LayoutLive, :live}
        )

      quote do
        @moduledoc false

        # use Bonfire.UI.Common.ComponentRenderHandler
        use Surface.LiveView, unquote(opts)

        @before_compile {Bonfire.UI.Common.Web, :__live_mount_before_compile__}
        @before_compile {Bonfire.UI.Common.Web, :__handle_params_before_compile__}
        @before_compile {Bonfire.UI.Common.Web, :__handle_info_before_compile__}
        @before_compile {Bonfire.UI.Common.Web, :__handle_event_before_compile__}
        @before_compile {Bonfire.UI.Common.Web, :__render_before_compile__}
        @after_compile {Bonfire.UI.Common.Web, :__render_after_compile__}
        @before_compile {Bonfire.UI.Common.Web, :__live_terminate_before_compile__}

        template_name =
          Bonfire.UI.Common.filename_for_module_template(__ENV__.module)

        embed_templates("#{template_name}.mjml", suffix: "_mjml")
        embed_templates("#{template_name}.text", suffix: "_text")

        unquote(surface_helpers())

        alias Bonfire.UI.Common.LivePlugs

        # on_mount(PhoenixProfiler)
      end
    end

    def stateful_component(_caller, opts \\ []) do
      # opts =
      #   Keyword.put_new(
      #     opts,
      #     :template_name,
      #     Bonfire.UI.Common.filename_for_module_template(opts[:env_module])
      #   )

      quote do
        @moduledoc false

        # use Bonfire.UI.Common.ComponentRenderHandler
        use Surface.LiveComponent, unquote(opts)

        @before_compile {Bonfire.UI.Common.Web, :__live_update_before_compile__}
        @before_compile {Bonfire.UI.Common.Web, :__handle_event_before_compile__}
        @before_compile {Bonfire.UI.Common.Web, :__render_before_compile__}
        @after_compile {Bonfire.UI.Common.Web, :__render_after_compile__}

        # data current_account, :any, from_context: :current_account
        # data current_user, :any, from_context: :current_user
        # data socket, :any

        unquote(surface_component_helpers())

        template_name =
          unquote(opts)[:template_name] ||
            Bonfire.UI.Common.filename_for_module_template(__ENV__.module)

        # |> IO.inspect(label: "template_name")

        embed_templates("#{template_name}.mjml", suffix: "_mjml")
        embed_templates("#{template_name}.text", suffix: "_text")
      end
    end

    def stateless_component(_caller, _opts \\ []) do
      quote do
        @moduledoc false

        @before_compile {Bonfire.UI.Common.Web, :__render_before_compile__}
        @after_compile {Bonfire.UI.Common.Web, :__render_after_compile__}

        # , unquote(opts) #, unquote(Bonfire.UI.Common.Web.take_components_opts(opts))
        # use Bonfire.UI.Common.ComponentRenderHandler
        use Surface.Component

        # AFTER `use Surface.Component` (FIFO) so it wraps the render/1 Surface
        # generates from the colocated `.sface` — makes this component fill its
        # own prop defaults, so converted plain-HEEx callers can `<Mod.render>`
        # it without Surface's call-site injection
        @before_compile {Bonfire.UI.Common.Web, :__surface_prop_defaults_before_compile__}

        # prop current_account, :any, from_context: :current_account
        # prop current_user, :any, from_context: :current_user
        prop socket, :any

        unquote(surface_component_helpers())

        template_name = Bonfire.UI.Common.filename_for_module_template(__ENV__.module)

        embed_templates("#{template_name}.mjml", suffix: "_mjml")
        embed_templates("#{template_name}.text", suffix: "_text")
      end
    end

    def macro_component(_caller, opts \\ []) do
      quote do
        @moduledoc false
        alias Surface.MacroComponent
        alias Surface.AST
        use MacroComponent, unquote(opts)
        import Phoenix.Component

        prop socket, :any

        unquote(surface_component_helpers())
      end
    end

    defp surface_component_helpers do
      quote do
        unquote(surface_helpers())

        # require SourceInspector
        # import Bonfire.UI.Common.Testing.Inspector

        alias Bonfire.UI.Common.Web

        prop source_inspector_attrs, :map, default: %{}
      end
    end

    defp surface_helpers do
      quote do
        unquote(live_view_basic_helpers())

        import Phoenix.Component, except: [slot: 2, slot: 3, attr: 3]

        # alias Surface.Components.Dynamic
        # alias Bonfire.UI.Common.Modular.StatelessComponent
        # alias Bonfire.UI.Common.Modular.StatefulComponent
        alias Surface.Components.Dynamic.Component, as: StatelessComponent
        alias Surface.Components.Dynamic.LiveComponent, as: StatefulComponent

        alias Surface.Components.Link
        alias Surface.Components.Link.Button
        # alias Surface.Components.LivePatch
        # alias Surface.Components.LiveRedirect

        alias Surface.Components.Form
        alias Surface.Components.Form.Field
        alias Surface.Components.Form.FieldContext
        alias Surface.Components.Form.Label
        alias Surface.Components.Form.ErrorTag
        alias Surface.Components.Form.Inputs
        alias Surface.Components.Form.HiddenInput
        alias Surface.Components.Form.HiddenInputs
        alias Surface.Components.Form.TextInput
        alias Surface.Components.Form.TextArea
        alias Surface.Components.Form.NumberInput
        alias Surface.Components.Form.RadioButton
        alias Surface.Components.Form.Select
        alias Surface.Components.Form.MultipleSelect
        alias Surface.Components.Form.OptionsForSelect
        alias Surface.Components.Form.DateTimeSelect
        alias Surface.Components.Form.TimeSelect
        alias Surface.Components.Form.Checkbox
        alias Surface.Components.Form.ColorInput
        alias Surface.Components.Form.DateInput
        alias Surface.Components.Form.TimeInput
        alias Surface.Components.Form.DateTimeLocalInput
        alias Surface.Components.Form.EmailInput
        alias Surface.Components.Form.PasswordInput
        alias Surface.Components.Form.RangeInput
        alias Surface.Components.Form.SearchInput
        alias Surface.Components.Form.TelephoneInput
        alias Surface.Components.Form.UrlInput
        alias Surface.Components.Form.FileInput
        alias Surface.Components.Form.TextArea

        unquote(component_aliases())

        Module.register_attribute(__MODULE__, :prop, persist: true)
        Module.register_attribute(__MODULE__, :data, persist: true)
        Module.register_attribute(__MODULE__, :slot, persist: true)
      end
    end
  end

  @doc """
  When used, dispatch to the appropriate controller/view/etc.
  """
  defmacro __using__(which) when is_atom(which) do
    apply(__MODULE__, which, [__CALLER__])
  end

  defmacro __using__({which, opts}) when is_atom(which) and is_list(opts) do
    apply(__MODULE__, which, [__CALLER__, opts])
  end

  # LiveView Native support (deprecated)
  defmacro maybe_native_plug do
    if Bonfire.Common.Extend.extension_enabled?(:live_view_native) do
      quote do
        plug LiveViewNative.SessionPlug
      end
    end
  end

  # This function renews the session ID and erases the whole
  # session to avoid fixation attacks. If there is any data
  # in the session you may want to preserve after log in/log out,
  # you must explicitly fetch the session data before clearing
  # and then immediately set it after clearing, for example:
  #
  #     defp renew_session(conn) do
  #       preferred_locale = get_session(conn, :preferred_locale)
  #
  #       conn
  #       |> configure_session(renew: true)
  #       |> clear_session()
  #       |> put_session(:preferred_locale, preferred_locale)
  #     end
  #
  def renew_session(conn) do
    Phoenix.Controller.delete_csrf_token()

    conn
    |> Plug.Conn.fetch_session()
    |> Plug.Conn.configure_session(renew: true)
    |> Plug.Conn.clear_session()
  end
end
