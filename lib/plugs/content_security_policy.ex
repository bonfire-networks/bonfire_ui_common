defmodule Bonfire.UI.Common.Plugs.ContentSecurityPolicy do
  @moduledoc """
  Adds to the response's `content-security-policy` header the directives that cannot break a page, and sends the script policy as `content-security-policy-report-only`, so a browser logs what an enforced policy would block without blocking it.

  Enforced: no plugins (`object-src 'none'`), no `<base>` hijack, forms only post to this instance, and images, media and frames only over https (remote avatars, media and oEmbed come from other servers). Report-only: scripts only from this instance and the CDNs the app loads from. It stays report-only until the inline scripts and handlers are gone, because an enforced policy that allows them would protect little.

  `form-action` also covers the redirects that follow a form post, so an external one goes through a local page that forwards by itself (see `Bonfire.UI.Common.ExternalForward`).

  Use after `put_secure_browser_headers`. Directives already in the header (Phoenix's `base-uri` and `frame-ancestors`, or a route's own policy) are kept, only missing ones are added. A plug that sets a directive of its own afterwards uses `put_directive/4`, so it does not replace the rest of the policy.

  Extra sources for `img-src` and `media-src` can be set in config: `config :bonfire_ui_common, Bonfire.UI.Common.Plugs.ContentSecurityPolicy, extra_media_sources: ["http://localhost:8080"]` (a list of source strings, empty by default). It is for local services on plain http, such as a media provider's image proxy in development. Production needs none, because `https:` is already allowed. Like the other enforced directives, it does not replace an `img-src` or `media-src` that is already in the header.

  The script sources can be set in config: `config :bonfire_ui_common, :csp_script_sources, ["'self'", "https://example.local"]`.
  """

  import Plug.Conn
  require Bonfire.Common.Config

  @enforced [
    {"object-src", "'none'"},
    {"base-uri", "'self'"},
    {"form-action", "'self'"},
    {"frame-ancestors", "'self'"},
    {"img-src", "'self' data: blob: https:"},
    {"media-src", "'self' data: blob: https:"},
    {"frame-src", "'self' https:"}
  ]

  # `'self'` plus the CDNs the app loads scripts from
  @script_sources [
    "'self'",
    "https://unpkg.com",
    "https://cdn.jsdelivr.net",
    "https://cdn.quilljs.com",
    "https://api.mapbox.com"
  ]

  @enforced_header "content-security-policy"
  @report_only_header "content-security-policy-report-only"
  @report_group "csp-endpoint"

  def init(opts), do: opts

  def call(conn, _opts) do
    conn
    |> add_missing(@enforced_header, enforced())
    |> add_missing(@report_only_header, [
      {"script-src", script_sources()},
      # browsers that know `report-to` use it and ignore `report-uri`; the others use `report-uri`
      {"report-uri", Bonfire.UI.Common.Plugs.CSPReport.path()},
      {"report-to", @report_group}
    ])
    |> put_reporting_endpoints()
    |> register_before_send(&Bonfire.UI.Common.ExternalForward.maybe_forward/1)
  end

  @doc "The `Reporting-Endpoints` header value naming the report group, or `nil` when the base URL is not https (browsers ignore the header otherwise)."
  def reporting_endpoints(base_url) when is_binary(base_url) do
    if String.starts_with?(base_url, "https://"),
      do: ~s(#{@report_group}="#{base_url}#{Bonfire.UI.Common.Plugs.CSPReport.path()}")
  end

  def reporting_endpoints(_), do: nil

  defp put_reporting_endpoints(conn) do
    case reporting_endpoints(Bonfire.Common.URIs.base_url()) do
      nil -> conn
      value -> put_resp_header(conn, "reporting-endpoints", value)
    end
  end

  @doc "Sets one directive of a policy header (the enforced one unless named), replacing that directive if it is there and keeping the others."
  def put_directive(conn, header \\ @enforced_header, name, value) do
    directives =
      conn
      |> directives(header)
      |> List.keystore(name, 0, {name, value})

    put_resp_header(conn, header, serialize(directives))
  end

  @doc "Removes one directive of a policy header (the enforced one unless named), keeping the others."
  def delete_directive(conn, header \\ @enforced_header, name) do
    directives =
      conn
      |> directives(header)
      |> List.keydelete(name, 0)

    put_resp_header(conn, header, serialize(directives))
  end

  defp add_missing(conn, header, wanted) do
    existing = directives(conn, header)

    missing = Enum.reject(wanted, fn {name, _} -> List.keymember?(existing, name, 0) end)

    put_resp_header(conn, header, serialize(existing ++ missing))
  end

  defp directives(conn, header) do
    conn
    |> get_resp_header(header)
    |> Enum.join(";")
    |> String.split(";", trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.map(fn directive ->
      case String.split(directive, " ", parts: 2) do
        [name, value] -> {name, value}
        [name] -> {name, ""}
      end
    end)
  end

  defp serialize(directives),
    do: Enum.map_join(directives, "; ", fn {name, value} -> String.trim("#{name} #{value}") end)

  # read at request time so a config change needs no recompile
  defp enforced do
    extra = extra_media_sources()

    Enum.map(@enforced, fn
      {name, value} when name in ["img-src", "media-src"] and extra != [] ->
        {name, Enum.join([value | extra], " ")}

      directive ->
        directive
    end)
  end

  defp extra_media_sources do
    Bonfire.Common.Config.get([__MODULE__, :extra_media_sources], [])
    |> List.wrap()
  end

  defp script_sources do
    # `'report-sample'` makes inline violations carry the first 40 characters of the offending script
    (Bonfire.Common.Config.get([:bonfire_ui_common, :csp_script_sources], @script_sources) ++
       ["'report-sample'"])
    |> Enum.uniq()
    |> Enum.join(" ")
  end
end
