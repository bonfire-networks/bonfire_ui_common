defmodule Bonfire.UI.Common.Routes do
  use Bonfire.Common.Config
  use Bonfire.Common.Localise
  import Untangle

  # list all resources that will be needed later when rendering page, see https://developer.mozilla.org/en-US/docs/Web/HTTP/Status/103
  def early_hints_shared(),
    do:
      Bonfire.Common.Config.get(
        [Bonfire.UI.Common.Routes, :early_hints, :common],
        [
          "/assets/bonfire_basic.css": [rel: "preload", as: "style"],
          "/images/icons/icons.css": [rel: "preload", as: "style"],
          "/images/icons/svg-inject.min.js": [rel: "preload", as: "script"]
        ],
        name: l("Early hints"),
        description: l("Common assets to send as early hints")
      )

  def early_hints_guest(),
    do:
      Bonfire.Common.Config.get(
        [Bonfire.UI.Common.Routes, :early_hints, :guest],
        [
          # here are resources needed by non-logged-in visitors
          # TODO: how can we avoid also including it for authed users?
          "/assets/bonfire_basic.js": [rel: "preload", as: "script"]
        ],
        name: l("Early hints"),
        description: l("Assets to send as early hints for guests (non logged in visitors)")
      ) ++ early_hints_shared()

  def early_hints_authed(),
    do:
      Bonfire.Common.Config.get(
        [Bonfire.UI.Common.Routes, :early_hints, :users],
        [
          # here are resources needed by logged-in visitors
          "/assets/bonfire_live.js": [rel: "preload", as: "script"]
        ],
        name: l("Early hints"),
        description: l("Assets to send as early hints for users (when logged in)")
      )

  # ++ early_hints_shared()

  @doc "Expands an early-hint path to its digest-fingerprinted version in prod (no-op in dev)."
  def expand_static_path(_conn, path) do
    Bonfire.Common.Config.endpoint_module().static_path(path)
  end

  defmacro __using__(_) do
    quote do
      def set_locale(conn, opts) do
        if !opts[:detect] and Bonfire.UI.Common.session_logged_in?(conn) do
          # the session has a login: `Bonfire.UI.Me.Plugs.LoadCurrentUser` sets the locale from their settings once it has loaded them, and a LiveView page sets it in its on_mount. Here only keep the browser's extras for them, with no user load and no browser detection. Nothing needs resetting: each request starts with an empty process dictionary, where Gettext's locale lives (Bandit clears it between keep-alive requests, `clear_process_dict`, and Cowboy uses a process per request), so until the user's locale is set it is the instance default.
          Bonfire.Common.Localise.put_browser_extras_in_session(conn)
        else
          detect_locale(conn)
        end
      end

      defp detect_locale(conn) do
        try do
          Bonfire.UI.Common.LivePlugs.Locale.detect_for_conn(conn)
        rescue
          e ->
            error(e, "Locale setting failed")

            %{conn | private: Map.put(conn.private, :cldr_locale, "en")}
        end
      end

      @doc """
      Rate limit plug for controllers.

      Reads configuration from `Application.get_env(:bonfire, :rate_limit)[key_prefix]` 
      with fallback to default options provided in the plug call.

      ## Options

        * `:key_prefix` - Atom prefix for the rate limit bucket key (required)
        * `:scale_ms` - Default time window in milliseconds (can be overridden by config)
        * `:limit` - Default number of requests (can be overridden by config)
        * `:method` - Optional HTTP method to rate limit (e.g., "POST"). If provided, only requests
                      with this method will be rate limited. All other methods pass through.

      ## Examples

          # Rate limit all requests
          plug :rate_limit, 
            key_prefix: :api,
            scale_ms: 60_000,
            limit: 100
          
          # Rate limit only POST requests (form submissions)
          plug :rate_limit, 
            key_prefix: :forms,
            scale_ms: 60_000,
            limit: 5,
            method: "POST"
      """
      if unquote(Mix.env()) == :test and System.get_env("ENABLE_RATE_LIMIT") != "yes" do
        def rate_limit(conn, _opts), do: conn
      else
        def rate_limit(conn, opts) do
          # Check if we should filter by HTTP method
          case Keyword.get(opts, :method) do
            nil ->
              # No method filter, rate limit all requests
              do_rate_limit(conn, opts)

            method when is_binary(method) ->
              # Only rate limit if method matches
              if conn.method == method do
                do_rate_limit(conn, opts)
              else
                conn
              end
          end
        end

        defp do_rate_limit(conn, opts) do
          key_prefix = Keyword.fetch!(opts, :key_prefix)
          ip = conn.remote_ip |> :inet.ntoa() |> to_string()
          default_scale_ms = Keyword.fetch!(opts, :scale_ms)
          default_limit = Keyword.fetch!(opts, :limit)

          case Bonfire.UI.Common.RateLimit.check(key_prefix, ip, default_scale_ms, default_limit) do
            :ok ->
              conn

            {:error, retry_after_seconds} ->
              Bonfire.UI.Common.Web.rate_limit_reached(conn, retry_after_seconds * 1_000, opts)
          end
        end
      end

      # Reads the session cookie (but does not write one unless the session is
      # modified). Used as the base for all browser and cacheable pipelines.
      pipeline :basic do
        plug(:fetch_session)
      end

      # Minimal pipeline for non-browser HTML routes that need a session.
      pipeline :basic_html do
        plug(:basic)
        plug(:accepts, ["html"])
      end

      # Minimal pipeline for JSON/ActivityPub routes that need a session.
      pipeline :basic_json do
        plug(:basic)
        plug(:accepts, ["activity+json", "json", "ld+json"])
      end

      # Content-type negotiation + HTTP/2 early hints for preloading assets.
      # Shared by :browser, :cacheable, and other pipelines that serve HTML.
      pipeline :browser_accepts do
        plug(:accepts, [
          "html",
          "activity+json",
          "json",
          "ld+json",
          "text",
          "markdown",
          "mjml",
          "xml",
          "atom+xml",
          "rss+xml",
          # calendar feeds and event files: Apple Calendar asks for `text/calendar` alone
          "ics",
          "swiftui",
          "jetpack"
        ])

        # a LiveView page renders only as HTML: this sets that format for one, and for a client asking for plain text renders the page's components as their emails
        plug(Bonfire.UI.Common.Plugs.LiveViewFormat)

        # callback expands paths to their digested versions in prod — without it the
        # hinted URL differs from the one the page references and browsers download both
        plug PlugEarlyHints,
          paths: Bonfire.UI.Common.Routes.early_hints_guest(),
          callback: &Bonfire.UI.Common.Routes.expand_static_path/2
      end

      @csrf_opts Plug.CSRFProtection.init([])

      @doc "Wraps `protect_from_forgery` to gracefully handle stale CSRF tokens by renewing the session and redirecting back."
      def safe_protect_from_forgery(conn, _opts) do
        Plug.CSRFProtection.call(conn, @csrf_opts)
      rescue
        e in Plug.CSRFProtection.InvalidCSRFTokenError ->
          msg = l("Your session expired, please try again.")
          error(e, msg)

          conn
          |> Bonfire.UI.Common.Web.renew_session()
          |> fetch_flash()
          |> Phoenix.Controller.put_flash(:error, msg)
          |> Phoenix.Controller.redirect(to: "/login?try_again")
          |> halt()
      end

      # CSRF protection + secure response headers (X-Frame-Options, CSP, etc.).
      # Must NOT be included in :cacheable pipelines — protect_from_forgery
      # writes a CSRF cookie that would be served to other users from CDN cache.
      pipeline :browser_security do
        plug(:safe_protect_from_forgery)
        plug(:put_secure_browser_headers)
        plug(Bonfire.UI.Common.Plugs.ContentSecurityPolicy)
      end

      # Locale detection, root layout, Gon JS config, and content-type
      # redirect detection. Safe to include in cacheable pipelines — does not
      # write session cookies or per-user state.
      # Note: if responses vary by locale, set a `Vary: Accept-Language` header
      # or use a locale-specific cache key in your proxy config.
      pipeline :browser_render do
        plug(:set_locale)
        plug(:browser_render_common)
      end

      # Same as :browser_render, but the locale is always detected from the browser, even when the session has a user. For controller pages that never load the user, so nothing would set their locale otherwise.
      pipeline :browser_render_detect do
        plug(:set_locale, detect: true)
        plug(:browser_render_common)
      end

      pipeline :browser_render_common do
        # detect Accept headers to serve JSON or HTML
        plug(Bonfire.UI.Common.Plugs.MaybeActivityRedirectPlug)

        # the browser's time zone, from its cookie, for controllers (a LiveView connect sends its own)
        plug(Bonfire.UI.Common.Plugs.ClientTimezonePlug)

        plug(:put_root_layout,
          html: {Bonfire.UI.Common.LayoutView, :root},
          swiftui: {Bonfire.UI.Common.LayoutView.SwiftUI, :root},
          jetpack: {Bonfire.UI.Common.LayoutView.Jetpack, :root}
        )

        # FIXME: disabled because of compilation issues with phoenix_gon
        plug(PhoenixGon.Pipeline,
          # FIXME: this doesn't take into account runtime config
          assets: &Bonfire.UI.Common.Routes.gon_js_config/0
        )

        # LiveView Native support (deprecated)
        # Bonfire.UI.Common.Web.maybe_native_plug()

        # plug(:load_current_auth) # do we need this here?

        # plug Bonfire.UI.Me.Plugs.Locale # TODO: skip guessing a locale if the user has one in preferences
      end

      # Interactive-only additions on top of :browser_render. NOT safe for
      # caching: fetch_live_flash carries per-user flash messages.
      pipeline :browser_ui do
        plug(:browser_render)

        # plug Bonfire.UI.Common.Plugs.AllowTestSandbox

        plug(:fetch_live_flash)
      end

      # Standard interactive browser pipeline.
      pipeline :browser do
        plug(:basic)
        plug(:browser_accepts)
        plug(:browser_security)
        plug(:browser_ui)
      end

      # Like :browser, but the locale is always detected from the browser (see :browser_render_detect). For controller routes that a logged-in user can reach and that do not load the user.
      pipeline :browser_guest do
        plug(:basic)
        plug(:browser_accepts)
        plug(:browser_security)
        plug(:browser_render_detect)
        plug(:fetch_live_flash)
      end

      # Like :browser but without CSRF — for routes that receive cross-origin
      # requests (e.g. ActivityPub inboxes, webhooks).
      pipeline :browser_unsafe do
        plug(:basic)
        plug(:browser_accepts)
        plug(:put_secure_browser_headers)
        plug(Bonfire.UI.Common.Plugs.ContentSecurityPolicy)
        plug(:fetch_live_flash)
      end

      # Rate-limits POST form submissions. Compose with :browser in a scope via
      # pipe_through([:browser, :throttle_forms]).
      pipeline :throttle_forms do
        plug(:basic)

        plug :rate_limit,
          method: "POST",
          key_prefix: :forms,
          scale_ms: 60_000,
          limit: if(Bonfire.Common.Config.env() in [:dev, :test], do: 90, else: 5)
      end

      # Base pipeline for public responses that CDNs and proxies may cache.
      # Use for non-HTML responses (SVG, JSON, images, etc.).
      # For full HTML pages with layout, use :cacheable_html instead.
      #
      # Includes :basic so the session can be read (allowing CacheControlPlug
      # to skip caching for authenticated users), and :browser_render for full HTML page rendering (locale, root layout, Gon JS config), but excludes :browser_security
      # so no CSRF cookie is written. As long as the session is not modified,
      # no Set-Cookie header is emitted.
      #
      # Use for controller actions or LiveView dead renders that return cacheable HTML. Cache-Control headers are NOT set here — add CacheControlPlug in each controller to choose TTL and purgeable options per route:
      #
      #   plug Bonfire.UI.Common.CacheControlPlug                    # defaults
      #   plug Bonfire.UI.Common.CacheControlPlug, purgeable: true   # longer TTLs
      #   plug Bonfire.UI.Common.CacheControlPlug, ttl: 3600         # explicit
      pipeline :cacheable do
        plug(:basic)
        plug(:browser_accepts)
        plug(:browser_render)
        plug(Bonfire.UI.Common.MaybeStaticGeneratorPlug)
      end

      # Convenience pipeline for public LiveView pages: guests may use the static/shared cache, while authenticated requests get the full browser stack and are marked private by CacheControlPlug.
      pipeline :cacheable_page do
        plug(:browser_or_cacheable)
        plug(Bonfire.UI.Common.CacheControlPlug, purgeable: false)
      end

      # Hybrid pipeline for LiveView routes that should serve from the static
      # disk/memory cache for unauthenticated guests, while still providing the
      # full interactive browser experience for logged-in users.
      #
      # On a cache HIT (unauthenticated, no query string):
      #   MaybeStaticGeneratorPlug halts — no CSRF token or flash in the response,
      #   ensuring the cached HTML is safe to serve to any visitor.
      #
      # On a cache MISS or authenticated request:
      #   MaybeCSRFPlug applies protect_from_forgery only for authenticated users
      #   (so their LiveView socket can connect), skipping CSRF for unauthenticated
      #   users (so their fresh HTML can be written to the static cache cleanly).
      #   fetch_live_flash then runs; if flash is present, cacheable_response? will
      #   block writing that response to the static cache.
      #
      # Compose with a :cacheable_* pipeline (e.g. :cacheable_post) to set
      # cache-control and surrogate-key headers for the specific route.
      pipeline :browser_or_cacheable do
        plug(:basic)
        plug(:browser_accepts)
        # Security headers are response headers — safe to set even on cache hits
        # because they are NOT embedded in the cached HTML body.
        plug(:put_secure_browser_headers)
        plug(Bonfire.UI.Common.Plugs.ContentSecurityPolicy)
        plug(:browser_render)
        plug(Bonfire.UI.Common.MaybeStaticGeneratorPlug)
        # CSRF only for authenticated users — unauthenticated responses must be
        # CSRF-token-free to be safely written to the shared static cache.
        plug(Bonfire.UI.Common.Plugs.MaybeCSRFPlug)
        plug(:fetch_live_flash)
      end

      # Pipeline for routes that should be embeddable in cross-origin iframes.
      # Removes the default x-frame-options: SAMEORIGIN header and replaces it
      # with CSP frame-ancestors. Configure allowed origins via IFRAME_ALLOWED_ORIGINS.
      pipeline :iframe_embeddable do
        plug(Bonfire.UI.Common.Plugs.IframeEmbeddablePlug)
      end

      pipeline :static_generator do
        plug(:basic_html)
        plug(Bonfire.UI.Common.StaticGeneratedPlug)
      end

      scope "/#{Bonfire.UI.Common.StaticGenerator.base_path()}" do
        pipe_through(:static_generator)

        match(
          :*,
          "/*path",
          Bonfire.UI.Common.StaticFallbackController,
          :fallback
        )
      end

      # Apple Universal Links — serves the app-site-association file
      # so macOS/iOS opens https:// links in the desktop app
      scope "/.well-known" do
        get("/apple-app-site-association", Bonfire.UI.Common.AppleAppSiteAssociation, :show)
      end

      # PWA manifest with the instance's name/icon, and the protocol handler it declares.
      # Not shadowed by Plug.Static, which only serves files that exist under /pwa/.
      scope "/pwa" do
        get("/manifest.webmanifest", Bonfire.UI.Common.PWAController, :manifest)
        get("/open", Bonfire.UI.Common.PWAController, :open)
      end

      # any widget declared embeddable, for other sites to frame; cached unless `CACHE_WIDGET_EMBEDS` is `false` (see `Bonfire.UI.Common.EmbedWidgetController`)
      scope "/embed/widget" do
        pipe_through([:browser_or_cacheable, :iframe_embeddable])

        get("/:id", Bonfire.UI.Common.EmbedWidgetController, :show)
      end

      # source of the instance's extensions, for admins (`RawCodeController` limits it to source folders and file types)
      scope "/extensions/code/raw" do
        pipe_through(:browser)
        pipe_through(:admin_required)

        match(
          :*,
          "/*path",
          Bonfire.UI.Common.RawCodeController,
          :code
        )
      end

      scope "/extensions/docs" do
        match(
          :*,
          "/*path",
          Bonfire.UI.Common.RawCodeController,
          :docs
        )
      end

      # Public endpoints with no session — safe to cache at CDN level
      scope "/" do
        pipe_through(:cacheable)

        get("/gen_avatar", Bonfire.UI.Common.GenAvatar, :generate)
        # an address without the signature answers 404 (see `Bonfire.UI.Common.GenAvatar.path/1`)
        get("/gen_avatar/:id", Bonfire.UI.Common.GenAvatar, :generate)
        get("/gen_avatar/:id/:sig", Bonfire.UI.Common.GenAvatar, :generate)
      end

      # no pipeline: needs no session, and must stay out of the static cache, as a link can be a secret (eg. an invite)
      get("/qr/:url/:sig", Bonfire.UI.Common.QRCodeController, :show)

      # pages anyone can view
      scope "/" do
        pipe_through(:browser_guest)

        get("/guest/crash_test", Bonfire.UI.Common.ErrorController, :crash_test)
        get("/guest/error", Bonfire.UI.Common.ErrorController, as: :error_guest)
        get("/guest/error/:code", Bonfire.UI.Common.ErrorController, as: :error_guest)
      end

      # LiveView pages anyone can view: their on_mount sets the locale, so they stay on :browser
      scope "/" do
        pipe_through(:browser)

        live("/crash_test", Bonfire.UI.Common.ErrorLive)
        live("/crash_test/:component", Bonfire.UI.Common.ErrorLive)

        # Design-system styleguide — renders the component vocabulary against the
        # live theme (approval gate / visual-regression anchor for theme work).
        live("/styleguide", Bonfire.UI.Common.StyleguideLive)

        live("/docs/:page", Bonfire.UI.Common.DocsLive)
      end

      # pages anyone can view, with throttling
      scope "/" do
        pipe_through([:throttle_forms, :browser_guest])

        post(
          "/LiveHandler/:live_handler",
          Bonfire.UI.Common.LiveHandlers.GracefulDegradation.Controller,
          :fallback
        )

        get(
          "/LiveHandler/:live_handler",
          Bonfire.UI.Common.LiveHandlers.GracefulDegradation.Controller,
          :fallback
        )

        post(
          "/LiveHandler/:live_handler/:action",
          Bonfire.UI.Common.LiveHandlers.GracefulDegradation.Controller,
          :fallback
        )

        get(
          "/LiveHandler/:live_handler/:action",
          Bonfire.UI.Common.LiveHandlers.GracefulDegradation.Controller,
          :fallback
        )

        post(
          "/session_redirect",
          Bonfire.UI.Common.SessionRedirectController,
          :set_and_redirect
        )
      end

      # pages only guests can view
      scope "/", Bonfire do
        pipe_through(:browser)
        pipe_through(:guest_only)
      end

      # pages you need an account to view
      scope "/", Bonfire do
        pipe_through(:browser)
        pipe_through(:account_required)
      end

      # pages you need to view as a user
      scope "/", Bonfire do
        pipe_through(:browser)
        pipe_through(:user_required)
      end

      # pages only admins can view
      scope "/settings/admin" do
        pipe_through(:browser)
        pipe_through(:admin_required)
      end
    end
  end

  @doc "Config keys to make available in JS (via Phoenix Gon lib)"
  def gon_js_config() do
    Config.get(:js_config, %{})
    |> Enum.into(
      %{
        # random_socket_id: Text.unique_integer()
      }
    )
  end
end
