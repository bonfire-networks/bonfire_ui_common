defmodule Bonfire.UI.Common.CSPHeadersTest do
  @moduledoc """
  Pages carry a Content-Security-Policy. The directives that cannot break a page (no plugins, no `<base>` hijack, forms only post to us, framing only by us) are enforced. The `script-src` part is report-only until the inline scripts and handlers are gone, so a violation is logged by the browser but nothing is blocked.

  Routes that set their own policy (embeddable pages, the GraphiQL explorer) keep it and still get the enforced directives, rather than losing them.
  """
  use Bonfire.UI.Common.ConnCase, async: false
  @moduletag :ui

  defp header(conn, name), do: conn |> Plug.Conn.get_resp_header(name) |> Enum.join("; ")

  defp directive(policy, name) do
    policy
    |> String.split(";")
    |> Enum.map(&String.trim/1)
    |> Enum.find(&String.starts_with?(&1, name <> " "))
  end

  for path <- ["/login", "/"] do
    test "GET #{path} sends the enforced directives and a report-only script policy" do
      conn = get(conn(), unquote(path))

      # control: the page itself rendered, with the secure headers and the directives Phoenix already sends
      assert conn.status in [200, 302]
      assert Plug.Conn.get_resp_header(conn, "x-content-type-options") == ["nosniff"]

      enforced = header(conn, "content-security-policy")
      assert directive(enforced, "base-uri") == "base-uri 'self'"
      assert directive(enforced, "frame-ancestors") =~ "'self'"

      assert directive(enforced, "object-src") == "object-src 'none'"
      assert directive(enforced, "form-action") == "form-action 'self'"

      # the script part must not be enforced yet: it would block our inline scripts
      refute enforced =~ "script-src"
      report_only = header(conn, "content-security-policy-report-only")
      assert directive(report_only, "script-src") =~ "'self'"
    end
  end

  test "the report-only policy names the report endpoint and asks for script samples; the enforced policy does not" do
    conn = get(conn(), "/login")

    report_only = header(conn, "content-security-policy-report-only")
    assert directive(report_only, "report-uri") == "report-uri /csp-report"
    assert directive(report_only, "report-to") == "report-to csp-endpoint"
    assert directive(report_only, "script-src") =~ "'report-sample'"

    enforced = header(conn, "content-security-policy")
    refute enforced =~ "report-uri"
    refute enforced =~ "report-to"
    refute enforced =~ "report-sample"

    # the header is sent only when the instance's base URL is https (browsers ignore it otherwise)
    expected =
      Bonfire.UI.Common.Plugs.ContentSecurityPolicy.reporting_endpoints(
        Bonfire.Common.URIs.base_url()
      )

    assert Plug.Conn.get_resp_header(conn, "reporting-endpoints") == List.wrap(expected)
  end

  test "Reporting-Endpoints names the route with an absolute https URL, and is skipped for http" do
    assert Bonfire.UI.Common.Plugs.ContentSecurityPolicy.reporting_endpoints(
             "https://bonfire.local"
           ) ==
             ~s(csp-endpoint="https://bonfire.local/csp-report")

    assert Bonfire.UI.Common.Plugs.ContentSecurityPolicy.reporting_endpoints(
             "http://bonfire.local"
           ) ==
             nil
  end

  test "an embeddable page keeps its own frame-ancestors and still gets the enforced directives" do
    user = fake_user!(fake_account!())

    {:ok, post} =
      Bonfire.Posts.publish(
        current_user: user,
        post_attrs: %{post_content: %{html_body: "an embeddable post"}},
        boundary: "public"
      )

    conn = get(conn(), "/comments/embed/#{post.id}")

    # control: the embeddable page rendered and sets its own frame-ancestors, as before
    assert conn.status == 200

    enforced = header(conn, "content-security-policy")
    assert directive(enforced, "frame-ancestors")
    assert directive(enforced, "base-uri") == "base-uri 'self'"
    assert directive(enforced, "object-src") == "object-src 'none'"
    assert directive(enforced, "form-action") == "form-action 'self'"
  end

  describe "extra media sources" do
    @extra_key [
      :bonfire_ui_common,
      Bonfire.UI.Common.Plugs.ContentSecurityPolicy,
      :extra_media_sources
    ]

    test "configured sources are appended to img-src and media-src of the enforced policy" do
      Process.put(@extra_key, ["http://localhost:8080"])

      enforced = header(get(conn(), "/login"), "content-security-policy")

      assert directive(enforced, "img-src") ==
               "img-src 'self' data: blob: https: http://localhost:8080"

      assert directive(enforced, "media-src") ==
               "media-src 'self' data: blob: https: http://localhost:8080"

      # control: the other directives are untouched
      assert directive(enforced, "frame-src") == "frame-src 'self' https:"
    end

    test "with none configured the img-src and media-src are unchanged" do
      enforced = header(get(conn(), "/login"), "content-security-policy")

      assert directive(enforced, "img-src") == "img-src 'self' data: blob: https:"
      assert directive(enforced, "media-src") == "media-src 'self' data: blob: https:"
    end
  end

  test "the GraphiQL explorer keeps its own policy and still gets the enforced directives" do
    conn = get(conn(), "/api/explore/simple")

    # control: its own policy is still there
    enforced = header(conn, "content-security-policy")
    assert enforced =~ "cdn.jsdelivr.net"

    assert directive(enforced, "object-src") == "object-src 'none'"
    assert directive(enforced, "form-action") == "form-action 'self'"
  end
end
