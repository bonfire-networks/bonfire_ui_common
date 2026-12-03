defmodule Bonfire.UI.Common.ErrorPageTest do
  @moduledoc """
  The endpoint's error page is sent for a request in any format, such as a fetch from another fediverse server with an ActivityPub `Accept`, and never fails itself, which would leave the request with no answer.
  """
  use Bonfire.UI.Common.ConnCase, async: true
  @moduletag :ui

  # as the endpoint does when a request fails: render the error page with its `render_errors` config, then raise the failure again
  defp error_page_for(accept, failure \\ %RuntimeError{message: "a failure"}, status \\ 500) do
    conn =
      build_conn(:get, "/")
      |> put_req_header("accept", accept)
      |> Phoenix.Controller.accepts(~w(html activity+json json ld+json))
      |> put_private(:phoenix_endpoint, Bonfire.Web.Endpoint)

    assert_error_sent(status, fn ->
      Phoenix.Endpoint.RenderErrors.__catch__(
        conn,
        :error,
        failure,
        [],
        Bonfire.Web.Endpoint.config(:render_errors)
      )
    end)
  end

  test "is sent as HTML to a browser" do
    # the positive first: the page this helper gets is the endpoint's real error page
    assert {500, _headers, body} = error_page_for("text/html")
    assert body =~ ~s(id="layout-error")
  end

  test "asks a browser that needs to sign in for it with the sign in form" do
    assert {401, _headers, body} =
             error_page_for(
               "text/html",
               %Bonfire.Fail.Auth{code: :needs_login, message: "Sign in to see this"},
               401
             )

    assert body =~ "Sign in to see this"
    assert body =~ ~s(id="login_submit_btn")
  end

  for accept <- [
        "application/activity+json",
        ~s(application/ld+json; profile="https://www.w3.org/ns/activitystreams"),
        "application/json"
      ] do
    test "is sent for a request that accepts `#{accept}`" do
      assert {500, _headers, body} = error_page_for(unquote(accept))
      assert body != ""
    end
  end
end
