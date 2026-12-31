defmodule Bonfire.UI.Common.ExternalForwardTest do
  @moduledoc """
  Browsers apply a page's `form-action 'self'` to the redirects that follow its form, so an external redirect after a form post goes through a local page that forwards by itself. Everything else redirects as before.
  """
  use Bonfire.UI.Common.ConnCase, async: false
  @moduletag :ui

  alias Bonfire.UI.Common.ExternalForward
  alias Bonfire.UI.Common.Plugs.ContentSecurityPolicy

  @target "https://client.example.local/callback?code=abc&state=xyz"

  # what a route behind the policy answers when it redirects to `url`
  defp redirect_from(method, url) do
    Plug.Test.conn(method, "/some/form")
    |> Map.put(:secret_key_base, Bonfire.Common.Config.endpoint_module().config(:secret_key_base))
    |> ContentSecurityPolicy.call([])
    |> Phoenix.Controller.redirect(external: url)
  end

  defp location(conn), do: conn |> Plug.Conn.get_resp_header("location") |> List.first()

  test "an external redirect after a form post goes to the page that forwards there" do
    response = redirect_from(:post, @target)

    assert location(response) == ExternalForward.path()
    # the target may carry a code, so it is only in the encrypted cookie
    refute response.resp_body =~ "client.example.local"
    refute inspect(response.resp_headers) =~ "client.example.local"
    assert forwarded_to(response) == @target
  end

  test "an app's own scheme is forwarded too" do
    assert redirect_from(:post, "myapp://oauth?code=abc") |> forwarded_to() ==
             "myapp://oauth?code=abc"
  end

  test "a GET redirects directly" do
    assert redirect_from(:get, @target) |> location() == @target
  end

  test "a form post that stays on this instance redirects directly" do
    own = String.trim_trailing(Bonfire.Common.URIs.base_url(), "/") <> "/about"
    assert redirect_from(:post, own) |> location() == own
  end

  test "a target the browser would run as a script never gets a page with a link to it" do
    for url <- ["javascript:alert(1)", "JavaScript:alert(1)", "data:text/html,x"] do
      assert redirect_from(:post, url) |> location() == url
    end
  end

  test "a target too long for a cookie redirects directly instead of failing" do
    url = "https://client.example.local/?" <> String.duplicate("a", 5_000)
    assert redirect_from(:post, url) |> location() == url
  end

  describe "the page" do
    defp open(response),
      do: response |> Phoenix.ConnTest.recycle() |> get(ExternalForward.path())

    test "isn't stored or named as referrer, and has neither a form nor a form-action" do
      page = redirect_from(:post, @target) |> open()

      assert page.status == 200
      assert Plug.Conn.get_resp_header(page, "cache-control") == ["no-store"]
      assert Plug.Conn.get_resp_header(page, "referrer-policy") == ["no-referrer"]

      assert [policy] = Plug.Conn.get_resp_header(page, "content-security-policy")
      assert policy =~ "object-src 'none'"
      refute policy =~ "form-action"
      assert page |> floki_response() |> Floki.find("form") == []
    end

    test "escapes the target" do
      url = ~s(https://client.example.local/?a="><b id="injected">)
      response = redirect_from(:post, url)

      assert forwarded_to(response) == url
      assert response |> open() |> floki_response() |> Floki.find("#injected") == []
    end

    test "forwards once, then leads to the home page" do
      page = redirect_from(:post, @target) |> open()
      assert page.status == 200

      again = page |> Phoenix.ConnTest.recycle() |> get(ExternalForward.path())
      assert Phoenix.ConnTest.redirected_to(again) == "/"
    end

    test "ignores a target it didn't save itself" do
      planted =
        conn()
        |> Plug.Test.put_req_cookie("_bonfire_forward", "https://evil.example.local/")
        |> get(ExternalForward.path() <> "?to=https://evil.example.local/")

      assert Phoenix.ConnTest.redirected_to(planted) == "/"
    end
  end
end
