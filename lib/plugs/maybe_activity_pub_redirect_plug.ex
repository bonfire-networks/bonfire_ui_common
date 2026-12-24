defmodule Bonfire.UI.Common.Plugs.MaybeActivityRedirectPlug do
  import Plug.Conn
  # import Untangle

  # NOTE: which requests are sent to the ActivityPub address goes by the start of the `Accept` header, and `ActivityPub.Web.Plugs.AcceptsPlug` has to answer the same ones with JSON, or it sends them back here

  def init(_opts), do: nil

  # TODO: an HTML request for a page that has an ActivityPub object (group, user, post) gets no way to find that object: no RFC 8288 `Link: <ap_id>; rel="alternate"; type="application/activity+json"` header, and (checked on one group page) no `<link rel="alternate">` in its head. Other servers, and our own `Fetcher` when a fetch returns HTML, look for one of these to resolve a pasted page URL. Check what pages serve, then add the header here for pages whose object federates, and the `<link>` tag in the layout
  def call(%{req_headers: req_headers} = conn, opts) do
    if Bonfire.Common.Utils.maybe_apply(Bonfire.Federate.ActivityPub, :federating?, [],
         fallback_return: false
       ) != false do
      with_headers(conn, Map.new(req_headers), opts)
    else
      conn
    end
  end

  def call(conn, _opts) do
    conn
  end

  def with_headers(
        %{params: _params} = conn,
        %{"accept" => "application/ld+json" <> _},
        _opts
      ) do
    conn |> maybe_redirect() |> not_acceptable_if_live_view()
  end

  def with_headers(
        %{params: _params} = conn,
        %{"accept" => "application/activity+json" <> _},
        _opts
      ) do
    conn |> maybe_redirect() |> not_acceptable_if_live_view()
  end

  def with_headers(
        %{params: _params} = conn,
        %{"accept" => "application/json" <> _},
        _opts
      ) do
    maybe_redirect(conn)
  end

  def with_headers(conn, _, _opts) do
    conn
  end

  # the instance root names no actor or object, and a server fetching it as ActivityPub (as Lemmy does after fetching one of our actors, to read the site's actor) is after the instance's own actor: the service actor, the one nodeinfo names
  def maybe_redirect(%{path_info: []} = conn) do
    case Bonfire.Common.Utils.maybe_apply(
           Bonfire.Federate.ActivityPub.NodeinfoAdapter,
           :application_actor_uri,
           [],
           fallback_return: nil
         ) do
      url when is_binary(url) ->
        conn
        |> Phoenix.Controller.redirect(external: url)
        |> halt()

      _ ->
        as_html_if_live_view(conn)
    end
  end

  def maybe_redirect(%{params: params} = conn) when not is_nil(params) do
    request_url = request_url(conn)

    # a page whose params name no object has nothing to redirect to, so it is served as it is
    with object when not is_nil(object) <- page_object(params),
         url when is_binary(url) and url != request_url <-
           Bonfire.Common.URIs.canonical_url(object) do
      conn
      |> Phoenix.Controller.redirect(external: url)
      |> halt()
    else
      _ -> as_html_if_live_view(conn)
    end
  end

  def maybe_redirect(conn) do
    as_html_if_live_view(conn)
  end

  # a LiveView page renders only as HTML, so when there is no actor or object to send the request to, a request that also accepts plain JSON gets the page as HTML rather than a 500 for a body that can't be sent in the format asked for. A request for ActivityPub only gets 406 instead (see `not_acceptable_if_live_view/1`)
  defp as_html_if_live_view(%{private: %{phoenix_live_view: _}} = conn),
    do: Phoenix.Controller.put_format(conn, "html")

  defp as_html_if_live_view(conn), do: conn

  # a request that asks for ActivityPub only, for a LiveView page that named no actor or object to redirect to, can't be answered in that format: it gets 406 here, before the page's own plugs (such as the login redirect) run
  defp not_acceptable_if_live_view(%{halted: true} = conn), do: conn

  defp not_acceptable_if_live_view(%{private: %{phoenix_live_view: _}} = conn) do
    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(:not_acceptable, "This page is not available as ActivityPub")
    |> halt()
  end

  defp not_acceptable_if_live_view(conn), do: conn

  # the object the page is about, loaded, since its ActivityPub id can't always be told from the URL: a group's, or any actor's made under the ULID scheme, is `/pub/<type>/<ULID>`, and a mirrored one's is its id on its own server. `nil` when the route names nothing we have, and the URL's params are used as before. No boundary check: this only says where its actor or object lives, which that endpoint guards
  defp page_object(params) do
    # a topic's page inside its group (`/&group/topic/<topic>`) names the group as `id` and the page's own object as `topic_id`
    # case params["id"] || params["username"] do
    case params["topic_id"] || params["id"] || params["username"] do
      id_or_username when is_binary(id_or_username) ->
        if Bonfire.Common.Types.is_uid?(id_or_username),
          do: loaded(id_or_username),
          else: by_username(id_or_username)

      _ ->
        nil
    end
  end

  defp by_username(username) do
    case Bonfire.Common.Utils.maybe_apply(Bonfire.Me.Characters, :by_username, [username],
           fallback_return: nil
         ) do
      {:ok, %{id: id}} -> loaded(id)
      _ -> nil
    end
  end

  # with what its canonical URL is read from: where it came from (an actor's on its character, anything else's on itself), and for a user whether it is a shared account, which makes it an organisation rather than a person (`prune:`, as each object has only some of these)
  defp loaded(id) do
    case Bonfire.Common.Needles.get(id, skip_boundary_check: true) do
      {:ok, object} ->
        Bonfire.Common.Repo.maybe_preload(object, [:peered, :shared_user, character: [:peered]],
          prune: true
        )

      _ ->
        nil
    end
  end
end
