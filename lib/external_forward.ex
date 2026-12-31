defmodule Bonfire.UI.Common.ExternalForward do
  @moduledoc """
  Lets a form post end at another site or app under `form-action 'self'`.

  Browsers other than Firefox apply a page's `form-action` to every redirect that follows its form, so an external redirect after a form post leaves the person on the page with the form, with no message. This happens after signing in to an OAuth client, subscribing at a payment gateway, or following someone from another instance.

  `Bonfire.UI.Common.Plugs.ContentSecurityPolicy`, which sets that policy, registers `maybe_forward/1` to run before each response is sent. It turns such a redirect into one to a local page (`path/0`), where the form's redirects end. That page then forwards by itself, which is a new navigation that `form-action` doesn't cover.

  The target travels in an encrypted cookie that is used once, not in the page's address: it can carry a sign-in code, and an address that forwards anywhere would be an open redirect.
  """

  use Untangle
  import Plug.Conn

  @path "/continue"
  @cookie "_bonfire_forward"

  # Plug raises on a cookie over 4096 bytes, and encrypting makes the target about a third longer
  @max_target_bytes 2_700

  # the page links to the target, and a browser runs these when they are clicked
  @script_schemes ~w(javascript data vbscript)

  @doc "The page that forwards by itself."
  def path, do: @path

  @doc "Before a response is sent: sends an external redirect that answers a form post through the page at `path/0`. Any other response is returned unchanged."
  def maybe_forward(%Plug.Conn{method: method, status: status} = conn)
      when method not in ["GET", "HEAD"] and status in [301, 302, 303] do
    with [target] <- get_resp_header(conn, "location"),
         true <- external?(target),
         true <- fits_cookie?(target) do
      %{conn | status: 303, resp_body: ""}
      |> put_resp_header("location", @path)
      |> put_resp_cookie(@cookie, target, cookie_opts())
    else
      _ -> conn
    end
  end

  def maybe_forward(conn), do: conn

  @doc "The target saved for this browser, if any, and the conn with it forgotten, so it is used once."
  def take_target(conn) do
    conn = fetch_cookies(conn, encrypted: [@cookie])
    {conn.cookies[@cookie], delete_resp_cookie(conn, @cookie)}
  end

  defp external?(target) do
    case URI.parse(target) do
      %URI{scheme: scheme} when is_binary(scheme) ->
        String.downcase(scheme) not in @script_schemes and
          not Bonfire.UI.Common.internal_go_path?(target)

      _ ->
        false
    end
  end

  defp fits_cookie?(target) when byte_size(target) <= @max_target_bytes, do: true

  defp fits_cookie?(target) do
    # without the target itself, which can carry a sign-in code
    warn(
      "external redirect after a form post is too long to forward (#{byte_size(target)} bytes), so browsers may block it"
    )

    false
  end

  defp cookie_opts do
    [
      encrypt: true,
      # only has to last until the browser follows the redirect
      max_age: 60,
      http_only: true,
      same_site: "Lax",
      secure: System.get_env("PUBLIC_PORT") == "443"
    ]
  end
end
