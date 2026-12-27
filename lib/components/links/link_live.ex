defmodule Bonfire.UI.Common.LinkLive do
  @moduledoc """
  Defines a link that will **link** to a `Page` or external URL, or **redirect** to a new LiveView.
  If you want to navigate to the same LiveView without remounting it, use `<LinkPatchLive>` instead.
  """

  use Bonfire.UI.Common.Web, :stateless_component
  # import Phoenix.Component

  @doc "The required path or URL to link to"
  prop to, :string, required: true

  @doc "The flag to replace the current history or push a new state (if linking to a LiveView)"
  prop replace, :boolean, default: false

  @doc "The CSS class for the generated `<a>` element"
  prop class, :css_class, default: ""

  @doc """
  The label for the generated `<a>` element, used for aria-label, and as the link text if no other content is provided (as a default slot).
  """
  prop label, :string

  @doc "What JS hook to attach to the link, if any (possibly overriding the default action of the link)"
  prop phx_hook, :string, default: nil
  prop id, :string, default: nil

  prop parent_id, :string, default: nil

  @doc "What LiveHandler and/or event name to send the patch event to, if any (possibly overriding the default action of the link)"
  prop event_handler, :string, default: nil

  @doc "What element (and it's parent view or stateful component) to send the event to"
  prop event_target, :string, default: nil

  @doc "What browser window/frame to target, eg. `_blank`. Defaults to the `link_target` found in context (set page-wide by embed views), or `_top`."
  prop target, :string, default: nil

  prop external_link_warnings, :boolean, default: false

  @doc """
  Additional attributes to add onto the generated element
  """
  prop opts, :keyword, default: []

  @doc """
  The content of the generated `<a>` element. If no content is provided,
  the value of property `label` is used instead.
  """
  slot default

  # Phoenix's `<.link>` raises on any scheme outside `Phoenix.LiveView.Utils`'s `@valid_uri_schemes`, which is a guard against `javascript:` etc, not a judgement that other protocols are invalid. Federated content routinely carries schemes that aren't on that list (`gemini:`, `ipfs:`, `magnet:`, `matrix:`, …) and one of them was enough to crash a whole activity render, so classify instead of allowlisting: execute-able schemes are shown as plain text, Phoenix's own list goes through `<.link>`, and anything else stays a working link via a plain `<a>`.
  @unsafe_schemes ~w(javascript data vbscript)
  # what LiveView's `navigate` accepts (paths and http(s) only — see `valid_live_navigation_destination!`)
  @navigable_schemes ~w(http https)
  # the rest of Phoenix's `@valid_uri_schemes`: valid in an href, but not navigable
  @phoenix_href_schemes ~w(ftp ftps mailto news irc gopher nntp feed telnet mms rtsp svn tel fax xmpp)

  defp link_opts(opts, label, target) do
    opts
    |> put_aria_label(label)
    |> maybe_put_noopener(target)
  end

  # an `aria-label` passed in `opts` is more specific than the `label`, so it wins (shared with `LinkPatchLive`)
  @doc false
  def put_aria_label(opts, label) do
    if label && !opts[:"aria-label"],
      do: Keyword.put(opts, :"aria-label", label),
      else: opts
  end

  defp maybe_put_noopener(opts, "_blank"), do: Keyword.put_new(opts, :rel, "noopener")
  defp maybe_put_noopener(opts, _), do: opts

  def render(assigns) do
    assigns
    |> assign(
      :target,
      assigns[:target] || e(assigns[:__context__], :link_target, nil) || "_top"
    )
    |> render_link()
  end

  defp render_link(%{event_handler: event_handler, phx_hook: phx_hook} = assigns)
       when is_binary(event_handler) or is_binary(phx_hook) do
    # TODO: How can I have a phx-click on an anchor without the browser also triggering the default navigation?
    # <a href={@to}
    if socket_connected?(assigns) do
      ~F"""
      <span
        data-to={@to}
        phx-value-to={@to}
        phx-click={@event_handler}
        phx-hook={@phx_hook}
        id={if @phx_hook,
          do:
            @id ||
              deterministic_dom_id(
                "LinkLive_event",
                @to,
                @label,
                @parent_id || @__context__[:tree_hash]
              )}
        phx-target={@event_target}
        class={@class}
        {...link_opts(@opts, @label, nil)}
      >
        {!-- FIXME: do not generate random ID to avoid re-rendering --}
        <#slot>{@label}</#slot>
      </span>
      """
    else
      # fallback to only using a link when LiveView is not available
      render_link(Map.drop(assigns, [:event_handler]))
    end
  end

  defp render_link(%{to: "http" <> _, external_link_warnings: true} = assigns) do
    ~F"""
    <p class="mb-4">{l(
        "This is an external link, please check where it leads before following it. If you have concerns it may be malicious you can check one of the URL or IP address reputation services below, or copy and paste the URL into the reputation tool of your choice."
      )}</p>

    <a
      phx-hook="Copy"
      id={@id ||
        deterministic_dom_id(
          "LinkLive_copy",
          @to,
          @label,
          @parent_id || @__context__[:tree_hash]
        )}
      href={@to}
      target={@target}
      class="float-right ml-4 flex items-center gap-2 btn btn-sm"
    >
      <#Icon iconify="ri:file-copy-line" class="size-4 shrink-0" />
      <span data-role="label">{l("Copy")}</span>
    </a>

    <Link
      to={@to}
      class={@class}
      opts={link_opts(@opts, @label, @target) |> Keyword.merge(target: @target)}
    >
      <#slot>{@label}</#slot>
    </Link>

    {!-- TODO: make these configurable --}
    {#case Unfurl.uri_host(@to)}
      {#match domain}
        <p class="mt-4 text-xs">
          {#case URI.encode_www_form(domain)}
            {#match url_encoded}
              Check URL:
              <Link
                to={"https://transparencyreport.google.com/safe-browsing/search?url=#{url_encoded}"}
                opts={@opts |> Keyword.merge(target: "_blank")}
                class="btn btn-sm"
              >{l("Google Safe Browsing")}</Link>

              <Link
                to={"https://urlscan.io/search/#page.url.keyword:#{url_encoded}*"}
                opts={@opts |> Keyword.merge(target: "_blank")}
                class="btn btn-sm"
              >{l("URLscan")}</Link>

              {!--
                    <Link
            to={"https://www.urlvoid.com/scan/#{url_encoded}"}
            opts={@opts |> Keyword.merge(target: "_blank")}
            class="btn btn-sm"
          >{l("URLvoid")}</Link>

          --}

              <Link
                to={"https://otx.alienvault.com/indicator/domain/#{url_encoded}"}
                opts={@opts |> Keyword.merge(target: "_blank")}
                class="btn btn-sm"
              >{l("AlienVault OTX")}</Link>

              <Link
                to={"https://www.virustotal.com/gui/search/#{url_encoded}"}
                opts={@opts |> Keyword.merge(target: "_blank")}
                class="btn btn-sm"
              >{l("VirusTotal")}</Link>

              <Link
                to={"https://sitecheck.sucuri.net/results/#{url_encoded}"}
                opts={@opts |> Keyword.merge(target: "_blank")}
                class="btn btn-sm"
              >{l("Sucuri")}</Link>

              <Link
                to={"https://safeweb.norton.com/report?url=#{url_encoded}"}
                opts={@opts |> Keyword.merge(target: "_blank")}
                class="btn btn-sm"
              >{l("Norton")}</Link>

              <Link
                to={"https://check.spamhaus.org/results/?query=#{url_encoded}"}
                opts={@opts |> Keyword.merge(target: "_blank")}
                class="btn btn-sm"
              >{l("SpamHaus")}</Link>

              <Link
                to={"https://mxtoolbox.com/SuperTool.aspx?action=blacklist:#{url_encoded}"}
                opts={@opts |> Keyword.merge(target: "_blank")}
                class="btn btn-sm"
              >{l("MX Toolbox")}</Link>
          {/case}
        </p>

        <p class="mt-4 text-xs">
          {#case Cache.maybe_apply_cached({Unfurl, :domain_ip_address}, domain, fallback_return: nil)
            ~> debug("IPadr")}
            {#match ip when is_binary(ip)}
              Check IP:
              <Link
                to={"https://www.abuseipdb.com/check/#{ip}"}
                opts={@opts |> Keyword.merge(target: "_blank")}
                class="btn btn-sm"
              >{l("AbuseIPDB")}</Link>

              <Link
                to={"https://otx.alienvault.com/indicator/ip/#{ip}"}
                opts={@opts |> Keyword.merge(target: "_blank")}
                class="btn btn-sm"
              >{l("AlienVault OTX")}</Link>

              <Link
                to={"https://www.projecthoneypot.org/ip_#{ip}"}
                opts={@opts |> Keyword.merge(target: "_blank")}
                class="btn btn-sm"
              >{l("Project Honeypot")}</Link>
            {#match _}
          {/case}
        </p>
    {/case}
    """
  end

  defp render_link(%{to: "http" <> _} = assigns) do
    case local_path(assigns.to) do
      # `<.link href>` rather than Surface's `<Link>`, whose `:attrs` drops any `opts` key it also writes itself (`id`)
      nil ->
        render_href_link(assigns)

      path ->
        assign(assigns, :to, path)
        |> do_render_link()
    end
  end

  # Fragment links scroll the current document — never give them a `target`
  # (in an embed it would open a new tab / navigate _top instead of scrolling).
  defp render_link(%{to: "#" <> _} = assigns) do
    ~F"""
    <Link to={@to} class={@class} opts={link_opts(@opts, @label, nil)}>
      <#slot>{@label}</#slot>
    </Link>
    """
  end

  defp render_link(%{__context__: %{current_app: :bonfire_pages}} = assigns) do
    # TODO: this should only apply to links to Page views, not internal pages
    ~F"""
    <Link
      to={@to}
      class={@class}
      opts={link_opts(@opts, @label, @target) |> Keyword.merge(target: @target)}
    >
      <#slot>{@label}</#slot>
    </Link>
    """
  end

  defp render_link(%{to: to} = assigns) when is_binary(to) and to != "" do
    case scheme_of(to) do
      # can execute in the page: never render as a link, which is what Phoenix's own guard is for
      scheme when scheme in @unsafe_schemes -> render_no_link(assigns)
      # a path or http(s) URL: all that LiveView `navigate` accepts, so let `target` decide as before
      scheme when is_nil(scheme) or scheme in @navigable_schemes -> do_render_link(assigns)
      # fine in an href but NOT navigable (`mailto:`, `tel:`, `xmpp:`, …), which would otherwise raise in the `navigate` clause whenever `target` is left at its default
      scheme when scheme in @phoenix_href_schemes -> render_href_link(assigns)
      # a real link that `<.link>` refuses to emit: emit the anchor ourselves
      _unlisted -> render_plain_anchor(assigns)
    end
  end

  defp render_link(assigns), do: render_no_link(assigns)

  # Local path when the URL is on this instance, else nil. The base prefix must
  # end at a path/query/fragment boundary so `https://myhost.evil.com` isn't
  # treated as local when base is `https://myhost`.
  defp local_path(url) do
    base = Bonfire.Common.URIs.base_url()

    if base != "" do
      case String.replace_prefix(url, base, "") do
        ^url -> nil
        "" -> "/"
        "/" <> _ = path -> path
        "?" <> _ = rest -> "/" <> rest
        "#" <> _ = rest -> "/" <> rest
        _ -> nil
      end
    end
  end

  defp scheme_of(to) do
    case URI.parse(to) do
      %URI{scheme: nil} -> nil
      %URI{scheme: scheme} -> String.downcase(scheme)
    end
  rescue
    # unparseable: treat as unsafe rather than guessing
    _ -> "javascript"
  end

  # for schemes `<.link>` won't emit: same attributes, no LiveView involvement (so no `data-phx-link` and no navigation attempt)
  defp render_plain_anchor(assigns) do
    ~F"""
    <a href={@to} class={@class} target={@target} {...link_opts(@opts, @label, @target)}>
      <#slot>{@label}</#slot>
    </a>
    """
  end

  defp render_no_link(assigns) do
    ~F"""
    <div data-name="no_link" class={@class} {...put_aria_label(@opts, @label)}>
      <#slot>{@label}</#slot>
    </div>
    """
  end

  # Only for a path or http(s) URL: `navigate` accepts nothing else, so the scheme dispatch above keeps `mailto:`, `tel:`, `xmpp:` etc away from here (they'd raise).
  #
  # In-app default (`_top`): use LiveView (SPA) `navigate` — fast client-side nav that stays in the current window. `target="_top"` is a browser no-op here.
  defp do_render_link(%{to: to, target: target} = assigns)
       when is_binary(to) and to != "" and target in [nil, "_top"] do
    render_navigate_link(assigns)
  end

  # Explicit target (e.g. `_blank` in an embed iframe): render a plain `href` link with NO `data-phx-link`, so the browser opens the target itself. Using LiveView `navigate` here would double-navigate, so the browser opens the new tab/window AND LiveView's click handler (which ignores `target` on nested click targets) also runs an in-frame live redirect.
  defp do_render_link(%{to: to} = assigns) when is_binary(to) and to != "" do
    render_href_link(assigns)
  end

  defp render_navigate_link(assigns) do
    ~F"""
    <.link
      navigate={@to}
      class={@class}
      replace={@replace}
      target={@target}
      {...link_opts(@opts, @label, @target)}
    >
      <#slot>{@label}</#slot>
    </.link>
    """
  end

  defp render_href_link(assigns) do
    ~F"""
    <.link href={@to} class={@class} target={@target} {...link_opts(@opts, @label, @target)}>
      <#slot>{@label}</#slot>
    </.link>
    """
  end
end
