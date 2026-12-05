defmodule Bonfire.UI.Common.RuntimeConfig do
  use Bonfire.Common.Localise

  @behaviour Bonfire.Common.ConfigModule
  def config_module, do: true

  # The names of the community links in the default config (`instance_welcome: [links: ...]`) are plain keys there, since a config file cannot call `l/1`. They are shown through `WidgetCommunityLinksLive.localised_links/1`, which looks them up in this extension's domain, so they are declared here for `mix gettext.extract` to find.
  localise_strings(["About Bonfire", "Forum", "Community Chat", "Contribute"])

  @doc """
  NOTE: you can override this default config in your app's `runtime.exs`, by placing similarly-named config keys below the `Bonfire.Common.Config.LoadExtensionsConfig.load_configs()` line
  """
  def config do
    import Config

    # Who may open each of this extension's instance settings tabs (`Bonfire.UI.Me.InstanceSettings`): `edit:` may change it, `read:` may only look. Keyword lists, so another extension or a flavour can override one field without restating the tab.
    config :bonfire_ui_me, Bonfire.UI.Me.InstanceSettings,
      tabs: [
        extensions: [access: [edit: :toggle]]
      ]

    # Getting-started steps for pages this extension serves, plus one that belongs to no feature at all. Declared here so their copy is compiled where `mix gettext.extract` can see it, while where each sends somebody can be an instance's own answer: a step names the config key holding its destination and the widget resolves that while rendering, since a declaration is itself config and cannot read config that has not finished loading.
    config :bonfire_ui_common, Bonfire.UI.Common.WidgetGettingStartedLive,
      actions_registry: [
        read_coc: %{
          title: l("Read the Code of Conduct"),
          rationale: l("A short read, so you know what to expect from the people here."),
          cta_label: l("Open the Code of Conduct"),
          # `/conduct` is where this always is, the way the footer's link to it is also a literal; whether there is anything on it is what this instance's terms say, which is what decides whether either is shown
          needs: &Bonfire.UI.Common.code_of_conduct_set?/0,
          cta_path: "/conduct"
        },
        # what nobody's feature covers: asking people what they want of the place. Where it goes, and any words the instance sets in place of these, are the feedback widget's settings, which `resolve` applies; an instance asking nothing (no form and no group) is not asking, and the step drops out rather than linking nowhere
        wishes: %{
          title: l("Tell us about your wishes"),
          rationale: l("Help shape what comes next: what you say drives what gets built."),
          cta_label: l("Share your wishes"),
          cta_path: {:config, :wishes_url},
          resolve: &Bonfire.UI.Common.WidgetFeedbackLive.getting_started_step/1
        }
      ]

    hostname = System.get_env("HOSTNAME", "localhost")
    port = System.get_env("PUBLIC_PORT", "4000")

    url =
      case port do
        "80" -> "http://#{hostname}"
        "443" -> "https://#{hostname}"
        _ -> "http://#{hostname}:#{port}"
      end

    config :bonfire_ui_common, :plausible_proxy,
      enabled: System.get_env("PLAUSIBLE_PROXY_ENABLED") in ["true", "1", "yes"],
      domain: System.get_env("PLAUSIBLE_DOMAIN", hostname),
      local_path: System.get_env("PLAUSIBLE_PROXY_LOCAL_PATH", "/js/plausible_script.js"),
      base_domain: System.get_env("PLAUSIBLE_PROXY_DOMAIN", "https://plausible.io"),
      script_path: System.get_env("PLAUSIBLE_PROXY_SCRIPT_PATH", "/js/script.js")

    # whether widget embeds (`/embed/widget/:id`) may be kept by the static cache and a proxy or CDN, purged when the widget changes; on unless `CACHE_WIDGET_EMBEDS` is `false`
    config :bonfire_ui_common, Bonfire.UI.Common.EmbedWidgetController,
      cache: System.get_env("CACHE_WIDGET_EMBEDS") not in ["false", "0", "no"]

    config :bonfire_ui_common,
      session_time_to_remember:
        System.get_env("SESSION_TTL", "#{div(to_timeout(day: 60), 1_000)}")
        |> String.to_integer()

    # Addresses (CIDR blocks) of reverse proxies whose forwarding headers (`x-forwarded-for` etc.) are believed, on top of loopback and private networks, which always count. A client connecting directly from anywhere else cannot choose its own address. See `Bonfire.UI.Common.Plugs.TrustedRemoteIp`.
    config :bonfire_ui_common,
      trusted_proxies:
        System.get_env("TRUSTED_PROXIES", "")
        |> String.split([",", " "], trim: true)

    config :bonfire, :rate_limit,
      disabled: System.get_env("ENABLE_RATE_LIMIT") == "no",
      forms: [
        scale_ms:
          System.get_env("RATE_LIMIT_FORMS_WINDOW_MS", "#{to_timeout(minute: 1)}")
          |> String.to_integer(),
        limit: System.get_env("RATE_LIMIT_FORMS_MAX", "5") |> String.to_integer()
      ],
      api: [
        scale_ms:
          System.get_env("RATE_LIMIT_API_WINDOW_MS", "#{to_timeout(minute: 1)}")
          |> String.to_integer(),
        limit: System.get_env("RATE_LIMIT_API_MAX", "60") |> String.to_integer()
      ],
      # requests per IP to the GraphQL endpoint
      graphql: [
        scale_ms:
          System.get_env("RATE_LIMIT_GRAPHQL_WINDOW_MS", "#{to_timeout(minute: 1)}")
          |> String.to_integer(),
        limit: System.get_env("RATE_LIMIT_GRAPHQL_MAX", "60") |> String.to_integer()
      ],
      # reset, sign-in and confirmation emails to one recipient address, whoever asks for them
      email_address: [
        scale_ms:
          System.get_env("RATE_LIMIT_EMAIL_ADDRESS_WINDOW_MS", "#{to_timeout(hour: 1)}")
          |> String.to_integer(),
        limit: System.get_env("RATE_LIMIT_EMAIL_ADDRESS_MAX", "10") |> String.to_integer()
      ]

    extra_api_origins =
      System.get_env("API_CORS_ORIGINS_EXTRAS", "")
      |> String.split(",")
      |> Enum.filter(&(&1 != ""))

    # Page load profiler (disabled by default)
    config :bonfire_ui_common, Bonfire.UI.Common.PageTimingStorage,
      enabled: System.get_env("PAGE_PROFILER_ENABLED") in ~w(true yes 1),
      max_entries: String.to_integer(System.get_env("PAGE_PROFILER_MAX_ENTRIES", "500"))

    config :bonfire_ui_common, :cors_routes, [
      # NOTE: the order matters, as the origins of the first matching route will be used
      %{
        paths: [
          "/pub/actors/",
          "/.well-known/oauth-authorization-server",
          "/.well-known/openid-configuration",
          "/.well-known/webfinger",
          "/.well-known/nodeinfo",
          "/openid/register",
          "/oauth/token",
          # media redirects, so web clients can load avatars and attachments with `crossorigin` (the uploads they redirect to send the same header)
          "/files/redir/"
        ],
        origins: "*"
      },
      %{
        paths: "/pub",
        origins:
          ([url, System.get_env("API_ACTIVITYPUB_CORS_ORIGIN")] ++ extra_api_origins)
          |> Enum.reject(&(is_nil(&1) or &1 == ""))
      },
      %{
        paths: "/api/graphql",
        origins:
          ([url, System.get_env("API_GRAPHQL_CORS_ORIGIN")] ++ extra_api_origins)
          |> Enum.reject(&(is_nil(&1) or &1 == ""))
      },
      %{
        paths: "/api/",
        origins:
          ([url, System.get_env("API_REST_CORS_ORIGIN")] ++ extra_api_origins)
          |> Enum.reject(&(is_nil(&1) or &1 == ""))
      },
      %{
        paths: "/",
        origins: []
      }
    ]

    ## HTTP Caching - Environment variables
    # - `CACHE_PURGE_ADAPTERS` — comma-separated adapter names or fully-qualified module names.
    #   Recognised short names: `varnish`, `nginx`, `cloudflare`, `static_generator`, `null`.
    #   Auto-detected from credentials if not set.
    # - `STATIC_CACHE_DEV=true` — enable static file caching in dev (writes to priv/static/public).
    #   Read by `config/dev.exs` into `config :bonfire_ui_common, static_cache_dev: true`,
    #   which is picked up at compile time by CacheControlPlug and at runtime here.
    # - `VARNISH_URL` — enables Varnish adapter (default: `http://localhost:80`)
    # - `NGINX_URL` — enables Nginx adapter (default: `http://localhost:80`); requires the `ngx_cache_purge` module or Nginx Plus — see `Bonfire.UI.Common.Cache.HTTPPurge.Nginx` for details.
    # - `CLOUDFLARE_ZONE_ID` + `CLOUDFLARE_API_TOKEN` — enables Cloudflare adapter

    varnish_url = System.get_env("VARNISH_URL")
    nginx_url = System.get_env("NGINX_URL")
    cf_zone = System.get_env("CLOUDFLARE_ZONE_ID")
    cf_token = System.get_env("CLOUDFLARE_API_TOKEN")
    static_cache_dev = Application.get_env(:bonfire_ui_common, :static_cache_dev, false)

    config :bonfire_common, Bonfire.Common.Cache.HTTPPurge,
      adapters:
        resolve_http_purge_adapters(varnish_url, nginx_url, cf_zone, cf_token, static_cache_dev),
      varnish_url: varnish_url || "http://localhost:80",
      nginx_url: nginx_url || "http://localhost:80",
      cloudflare_zone_id: cf_zone,
      cloudflare_api_token: cf_token

    config :bonfire_ui_common, Bonfire.UI.Common.MaybeStaticGeneratorPlug,
      # store cached files in memory when they get hit often (0 meams disabled)
      memory_cache_threshold:
        System.get_env("STATIC_GENERATE_MEMORY_CACHE_THRESHOLD", "0") |> String.to_integer()
  end

  defp resolve_http_purge_adapters(
         varnish_url,
         nginx_url,
         cf_zone,
         cf_token,
         static_cache_dev \\ false
       ) do
    case System.get_env("CACHE_PURGE_ADAPTERS") do
      env when env not in [nil, ""] ->
        env
        |> String.split(",", trim: true)
        |> Enum.flat_map(fn str ->
          adapter =
            case String.trim(str) do
              "varnish" -> Bonfire.UI.Common.Cache.HTTPPurge.Varnish
              "nginx" -> Bonfire.UI.Common.Cache.HTTPPurge.Nginx
              "cloudflare" -> Bonfire.UI.Common.Cache.HTTPPurge.Cloudflare
              "static_generator" -> Bonfire.UI.Common.Cache.HTTPPurge.StaticGenerator
              "null" -> Bonfire.Common.Cache.HTTPPurge.Null
              other -> Bonfire.Common.Types.maybe_to_module(other, false)
            end

          if is_atom(adapter) and not is_nil(adapter), do: [adapter], else: []
        end)
        |> case do
          [] -> [Bonfire.Common.Cache.HTTPPurge.Null]
          adapters -> adapters
        end

      _ ->
        # Auto-detect from presence of credentials
        detected =
          [
            {static_cache_dev, Bonfire.UI.Common.Cache.HTTPPurge.StaticGenerator},
            {varnish_url, Bonfire.UI.Common.Cache.HTTPPurge.Varnish},
            {nginx_url, Bonfire.UI.Common.Cache.HTTPPurge.Nginx},
            {cf_zone && cf_token, Bonfire.UI.Common.Cache.HTTPPurge.Cloudflare}
          ]
          |> Enum.flat_map(fn
            {nil, _} -> []
            {false, _} -> []
            {_, adapter} -> [adapter]
          end)

        if detected == [], do: [Bonfire.Common.Cache.HTTPPurge.Null], else: detected
    end
  end
end
