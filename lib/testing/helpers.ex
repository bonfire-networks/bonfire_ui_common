defmodule Bonfire.UI.Common.Testing.Helpers do
  # read by the `live/2` and `get/2` test macros
  @endpoint Application.compile_env!(:bonfire, :endpoint_module)

  use Surface.LiveViewTest
  import Phoenix.LiveViewTest
  use Bonfire.Common.E
  import ExUnit.Assertions
  import Plug.Conn
  import Phoenix.ConnTest
  import Untangle
  # alias Bonfire.UI.Common.Web
  alias Bonfire.Data.Identity.Account
  alias Bonfire.Data.Identity.User
  # alias Surface.Components.Dynamic
  # alias Surface.Components.Context
  alias Bonfire.Common.TestInstanceRepo
  alias Surface.Components.Dynamic.Component, as: StatelessComponent
  alias Surface.Components.Dynamic.LiveComponent, as: StatefulComponent

  @doc """
  A CSS selector for a stateful component whose id comes from `Bonfire.UI.Common.ComponentID.new/3`, eg. `component_selector(Bonfire.Classify.Web.JoinButtonLive, id(group))`, whichever parent rendered it. Options:
  - `parent:` only the one rendered with that parent id (as passed to `new/3`), eg. to tell the group hero's Follow button from the Join button's own follow toggle for the same group
  - `suffix:` an element whose id is derived from the component's, eg. `"-leave"` for the Leave dialog's button
  """
  def component_selector(component_module, object_id, opts \\ []) do
    start =
      case opts[:parent] do
        nil -> "#{Bonfire.UI.Common.ComponentID.id_prefix(component_module)}_"
        parent -> Bonfire.UI.Common.ComponentID.deterministic_id(component_module, parent)
      end

    "[id^='#{start}'][id$='_for_#{object_id}#{opts[:suffix]}']"
  end

  def fake_account!(attrs \\ %{}, opts \\ []),
    do: Bonfire.Common.Utils.maybe_apply(Bonfire.Me.Fake, :fake_account!, [attrs, opts])

  def fake_user!(account \\ %{}, attrs \\ %{}, opts \\ []),
    do: Bonfire.Common.Utils.maybe_apply(Bonfire.Me.Fake, :fake_user!, [account, attrs, opts])

  def fancy_fake_user!(name, opts \\ []) do
    # repo().delete_all(ActivityPub.Object)
    id = Needle.UID.generate(User)

    opts =
      opts
      |> Keyword.put_new(:name, "#{name} #{id}")

    user = fake_user!(Map.new(opts), Map.new(opts |> Keyword.put_new(:id, id)), opts)

    display_username =
      Bonfire.Common.Utils.maybe_apply(
        Bonfire.Me.Characters,
        :display_username,
        [user, true]
      )

    [
      user: user,
      username: display_username,
      # url_on_local:
      #   "@" <>
      #     display_username <>
      #     "@" <> Bonfire.Common.URIs.base_domain(Bonfire.Me.Characters.character_url(user)),
      canonical_url:
        Bonfire.Common.Utils.maybe_apply(
          Bonfire.Me.Characters,
          :character_url,
          [user]
        ),
      friendly_url:
        "#{Bonfire.Common.URIs.base_url()}#{Bonfire.Common.URIs.path(user) || "/@#{display_username}"}"
    ]
  end

  def fancy_fake_user_on_test_instance(opts \\ []) do
    TestInstanceRepo.apply(fn -> fancy_fake_user!("Remote", opts) end)
  end

  def fake_admin!(account \\ %{}, attrs \\ %{}, opts \\ []) do
    user = fake_user!(account, attrs, opts)

    {:ok, user} =
      Bonfire.Common.Utils.maybe_apply(Bonfire.Me.Users, :make_admin, [
        user,
        [skip_boundary_check: true]
      ])

    user
  end

  def fake_user_and_conn!(account \\ fake_account!()) do
    user = fake_user!(account)
    conn = conn(account: account, user: user)
    {user, conn}
  end

  @doc """
  Render a STATELESS component (Surface OR converted plain function component) by module.
  Checks `component_type`: a still-Surface module renders via `render_surface`, a converted
  plain function component via `render_component(&mod.render/1, …)`.
  """
  def render_stateless(component, assigns \\ [], context \\ []) do
    case Bonfire.UI.Common.component_type(component) do
      type when type in [Surface.Component, Surface.LiveComponent] ->
        # called directly, since `render_surface` resets the context; the defaults are what a Surface template would fill in
        render_component(
          &component.render/1,
          component
          |> Surface.default_props()
          |> Map.new()
          |> Map.merge(%{__context__: Map.new(context)})
          |> Map.merge(Map.new(assigns))
        )

      _ ->
        render_component(
          &component.render/1,
          Map.merge(%{__context__: context}, Map.new(assigns))
        )
    end
  end

  @doc """
  Render a STATEFUL component (Surface OR converted plain live component) by module.
  Checks `component_type`: a still-Surface module renders via `render_surface`, a converted
  plain live component via `render_component(mod, …)` (with an `id`).
  """
  def render_stateful(component, assigns \\ %{}, context \\ []) do
    case Bonfire.UI.Common.component_type(component) do
      Surface.LiveComponent ->
        assigns = assigns |> Enum.into(%{__context__: context})

        render_surface do
          ~F"""
          <StatefulComponent
            module={component}
            id={e(assigns, :id, nil) || Needle.UID.generate()}
            {...assigns}
          />
          """
        end

      _ ->
        assigns = Map.merge(%{__context__: context}, Map.new(assigns))
        render_component(component, Map.put_new_lazy(assigns, :id, &Needle.UID.generate/0))
    end
  end

  @doc """
  Simulates typing in a `LiveSelect` autocomplete: notifies the component (un-hides the
  dropdown), then pushes `"live_select_change"` to `target` (the configured
  `event_target`). Returns the LiveSelect DOM id; pass `ls_id` if the page has several.
  """
  def live_select_simulate_search(view, target, text, ls_id \\ nil) do
    ls_id =
      ls_id || find_live_select_id(view) ||
        (
          # content may render async (two-phase mount)
          live_async_wait(view)
          find_live_select_id(view)
        ) ||
        raise "No LiveSelect component found on the page"

    view
    |> with_target("##{ls_id}")
    |> render_hook("change", %{"text" => text})

    view
    |> with_target(target)
    |> render_hook("live_select_change", %{
      "id" => ls_id,
      "text" => text,
      "field" => "multi_select"
    })

    ls_id
  end

  defp find_live_select_id(view) do
    render(view)
    |> Floki.parse_document!()
    |> Floki.attribute("[phx-hook=LiveSelect]", "id")
    |> List.first()
  end

  @doc """
  Wait for the LiveView to receive any queued PubSub broadcasts
  """
  def live_pubsub_wait(%{view: %{pid: pid}}) do
    live_pubsub_wait(pid)
  end

  def live_pubsub_wait(%{pid: pid}) do
    live_pubsub_wait(pid)
  end

  def live_pubsub_wait(pid) when is_pid(pid) do
    # see https://elixirforum.com/t/testing-liveviews-that-rely-on-pubsub-for-updates/40938/5
    _ = :sys.get_state(pid)
  end

  def live_async_wait(%{pid: pid} = liveview) do
    live_pubsub_wait(pid)
    render_async(liveview)
  end

  def live_async_wait(%{view: %{pid: _pid} = liveview}) do
    live_async_wait(liveview)
  end

  def wait_async(liveview) do
    liveview
    |> PhoenixTest.unwrap(fn view ->
      live_async_wait(view)
    end)
  end

  @doc """
  Calls `fun` until it returns something other than `nil`, `false` or `[]`, up to `tries` times 50ms apart (2 seconds by default), and returns its last result. For what arrives a moment later from another process, eg. a broadcast's update to a component, or the `Accept` another instance sends back for a follow, rather than a fixed sleep.

      assert eventually(fn -> Follows.following?(me, someone_elsewhere) end)
  """
  def eventually(fun, tries \\ 40) do
    case fun.() do
      result when result in [nil, false, []] and tries > 0 ->
        Process.sleep(50)
        eventually(fun, tries - 1)

      result ->
        result
    end
  end

  @doc """
  The static render a browser gets from a GET of `path`, as a `PhoenixTest` session, with no LiveView connected.

  `PhoenixTest.visit/2` connects a LiveView on every LiveView page. A guest has no LiveView socket, so a guest sees only this render: use it to test what a guest gets. Assert on it with `assert_has/3`, `refute_has/3` and the other `PhoenixTest` helpers.

      conn()
      |> get_conn_render("/groups/discover")
      |> assert_has("a[data-id=next_page]")

  Redirects are not followed: the session holds the 3xx response. Clicking a link from the session goes through `visit/2`, which connects a LiveView on a LiveView page; call this again with the link's path to stay on the static render.
  """
  def get_conn_render(%Plug.Conn{} = conn, path) when is_binary(path) do
    conn
    |> Phoenix.ConnTest.dispatch(Bonfire.Common.Config.endpoint_module(), :get, path, nil)
    # `PhoenixTest.Static` is internal to PhoenixTest 0.14, which has no public route to a session on the static render
    |> PhoenixTest.Static.build()
  end

  @doc """
  The `href` of the one element `selector` finds on the static render in a `get_conn_render/2` session, to fetch with `get_conn_render/2` again.

  Clicking the link through `PhoenixTest.click_link/3` goes through `visit/2`, which connects a LiveView, so a guest test reads the href and fetches it instead:

      conn()
      |> get_conn_render("/users")
      |> static_href("a[data-id=next_page]")
  """
  def static_href(session, selector) do
    PhoenixTest.unwrap(session, fn conn ->
      send(
        self(),
        {:static_href,
         conn
         |> html_response(200)
         |> Floki.parse_document!()
         |> Floki.find(selector)
         |> Floki.attribute("href")}
      )

      conn
    end)

    assert_received {:static_href, hrefs}
    assert [href] = hrefs
    href
  end

  @doc """
  The LiveView the composer lives in: the sticky `PersistentLive` child where the page has one, else the page itself.

  Read or submit the composer through this rather than the page. A Reply press reaches the composer as a message to that child (`PersistentLive.maybe_send/2`), and `render/1` on the child is a synchronous call, so the message is handled before the read. The page's copy can still show the composer's unopened defaults.
  """
  def composer_view(%Phoenix.LiveViewTest.View{} = view),
    do: find_live_child(view, "persistent") || view

  @doc """
  Opens one of the composer's lazily loaded menus (e.g. `composer_audience_picker` or `composer_visibility_picker`) by pressing its trigger, as a person would, so its `load` event runs before its options are read.
  """
  def open_menu(composer_view, dropdown_id),
    do: composer_view |> element("##{dropdown_id}_trigger") |> render_click()

  @doc "Opens an activity's \"More actions\" menu in a `PhoenixTest` session, so the rows it loads on opening (boundary details, edit, delete…) are rendered. Expects a single activity menu on the page."
  def open_more_menu(session),
    do:
      PhoenixTest.click_button(
        session,
        "[data-id=more_menu] button[id$=_trigger]",
        "More actions"
      )

  @doc """
  Submits the composer with `content`, as pressing Post would.

  The fields the composer already holds are sent along, so this finishes whatever the page set up, such as a Reply press's `reply_to`, `context_id` and boundaries. `extra_params` adds or overrides fields, e.g. `%{"context_id" => group_id}` to post into a group from a page that sets none.

  `open: selector` first presses the button that opens the composer on this page, such as a group page's `#inline_composer_placeholder_open` or the `[data-role=composer_button]` one, so the composer holds what that button gives it (a group's `context_id` and boundaries) rather than what a test passes by hand.

  Takes a `PhoenixTest` session, returning the session, or a `LiveViewTest` view, returning the render result. `PhoenixTest` cannot fill the body itself, since the editor fills a hidden input from JS.
  """
  def submit_composer(session_or_view, content, extra_params \\ %{}, opts \\ [])

  def submit_composer(%Phoenix.LiveViewTest.View{} = view, content, extra_params, opts) do
    if selector = opts[:open], do: view |> element(selector) |> render_click()

    view
    |> composer_view()
    |> element("#smart_input_form")
    |> render_submit(
      Map.merge(%{"post" => %{"post_content" => %{"html_body" => content}}}, extra_params)
    )
  end

  def submit_composer(session, content, extra_params, opts),
    do: PhoenixTest.unwrap(session, &submit_composer(&1, content, extra_params, opts))

  @doc """
  The current assigns of a LiveView, given a `PhoenixTest` session, a `LiveViewTest` view, or a pid.

  For working out why a test sees what it sees; assert on rendered output rather than on assigns.

      live_assigns(session)[:feed_filters]
  """
  def live_assigns(%{view: %{pid: pid}}), do: live_assigns(pid)
  def live_assigns(%{pid: pid}), do: live_assigns(pid)
  def live_assigns(pid) when is_pid(pid), do: :sys.get_state(pid).socket.assigns

  @doc """
  Stop a specific LiveView
  """
  def live_view_stop(view) do
    # see https://elixirforum.com/t/testing-liveview-and-presence-how-to-simulate-a-user-has-left-e-g-closed-tab/58296/10
    GenServer.stop(view.pid())
  end

  @doc """
  Disconnect all LiveViews associated with current user or account
  """
  def live_sockets_disconnect(context) do
    # see https://hexdocs.pm/phoenix_live_view/security-model.html#disconnecting-all-instances-of-a-live-user
    Bonfire.Common.Utils.maybe_apply(
      Bonfire.Me.Users.LiveHandler,
      :disconnect_sockets,
      [context]
    )
  end

  def session_conn(conn \\ build_conn()),
    do: Plug.Test.init_test_session(conn, %{})

  def conn(), do: conn(session_conn(), [])
  def conn(%Plug.Conn{} = conn), do: conn(conn, [])
  def conn(filters) when is_list(filters), do: conn(session_conn(), filters)

  def conn(conn, filters) when is_list(filters),
    do: Enum.reduce(filters, conn, &conn(&2, &1))

  def conn(conn, {:account, %Account{id: id}}),
    do: put_session(conn, :current_account_id, id)

  def conn(conn, {:account, account_id}) when is_binary(account_id),
    do: put_session(conn, :current_account_id, account_id)

  def conn(conn, {:user, %User{id: id}}),
    do: put_session(conn, :current_user_id, id)

  def conn(conn, {:user, user_id}) when is_binary(user_id),
    do: put_session(conn, :current_user_id, user_id)

  # where to go after signing in, as the browser would send it back: the encrypted cookie `set_go_after/2` sets
  def conn(conn, {:go, path}) when is_binary(path) do
    %{value: value} =
      conn
      |> Map.put(
        :secret_key_base,
        Bonfire.Common.Config.endpoint_module().config(:secret_key_base)
      )
      |> Bonfire.UI.Common.set_go_after(path)
      |> Map.get(:resp_cookies)
      |> Map.fetch!("_bonfire_go")

    Plug.Test.put_req_cookie(conn, "_bonfire_go", value)
  end

  @doc "Where a response says to go after signing in: what the app itself (`Bonfire.UI.Common.go_after/1`) reads on the next request, with the cookies the browser would send back."
  def go_target(%Plug.Conn{} = response) do
    Phoenix.ConnTest.recycle(response)
    |> Map.put(:secret_key_base, Bonfire.Common.Config.endpoint_module().config(:secret_key_base))
    |> Bonfire.UI.Common.go_after()
  end

  @doc "Where the answer to a form post leads outside this instance: follows it to the page that forwards by itself (see `Bonfire.UI.Common.ExternalForward`), as a browser would, and returns that page's target."
  def forwarded_to(%Plug.Conn{} = response) do
    path = redirected_to(response, 303)
    assert path == Bonfire.UI.Common.ExternalForward.path()

    doc = response |> recycle() |> get(path) |> floki_response()

    assert [target] = Floki.attribute(doc, "a[data-role=forward_link]", "href")
    assert Floki.attribute(doc, "meta[http-equiv=refresh]", "content") == ["0;url=" <> target]
    target
  end

  def find_flash(view_or_doc) do
    messages = Floki.find(view_or_doc, ".app_notifications .flash [data-id='flash']")
    # |> info()

    case messages do
      [_, _ | _] -> throw(:too_many_flashes)
      short -> short
    end
  end

  def assert_flash(%Phoenix.LiveViewTest.View{} = view, kind, message) do
    assert_flash(render(view), kind, message)
  end

  def assert_flash(html, _kind, message) do
    assert_flash_message(html, message)
    # FIXME:
    # assert_flash_kind(html, kind)
  end

  def assert_flash_kind(flash, :error) do
    id = floki_attr(flash, "data-type")
    assert "error" in id
  end

  def assert_flash_kind(flash, :info) do
    id = floki_attr(flash, "data-type")
    assert "info" in id
  end

  def assert_flash_message(flash, %Regex{} = r),
    do: assert(Floki.text(flash) =~ r)

  def assert_flash_message(flash, bin) when is_binary(bin),
    do: assert(Floki.text(flash) =~ bin)

  @doc deprecated: "Use find_form_field_error/2 instead"
  def find_form_error(doc, name),
    do: Floki.find(doc, "span.invalid-feedback[phx-feedback-for='#{name}']")

  @doc deprecated: "Use assert_form_field_error/3 instead"
  def assert_field_good(doc, name) do
    assert [field] = Floki.find(doc, "#" <> name)
    assert [] == find_form_error(doc, name)
    field
  end

  @doc deprecated: "Use assert_form_field_error/3 instead"
  def assert_field_error(doc, name, error) do
    assert [field] = Floki.find(doc, "#" <> name)
    assert [err] = find_form_error(doc, name)
    assert Floki.text(err) =~ error
    field
  end

  @doc """
  Helper function to test errors in form fields. Compatible with most recent versions of phoenix, unlike deprecated
  assert_field_error.
  """
  def assert_form_field_error(doc, field_qualifiers, error) do
    input_name = qualifiers_to_input_name(field_qualifiers)
    assert [err] = find_form_field_error(doc, input_name)
    assert Floki.text(err) =~ error
  end

  def find_form_field_error(doc, field_qualifier),
    do: Floki.find(doc, "span[phx-feedback-for='#{field_qualifier}']")

  def assert_form_field_good(doc, field_name, field_qualifiers) do
    assert [field] = Floki.find(doc, field_name)
    input_name = qualifiers_to_input_name(field_qualifiers)
    assert [] = find_form_field_error(field, input_name)
  end

  def qualifiers_to_input_name([first | rest]) do
    fields = Enum.map(rest, &"[#{&1}]") |> Enum.join()
    first <> fields
  end

  ### floki_attr

  def floki_attr(elem, :class),
    do:
      Enum.flat_map(
        floki_attr(elem, "class"),
        &String.split(&1, ~r/\s+/, trim: true)
      )

  def floki_attr(elem, attr) when is_binary(attr),
    do: Floki.attribute(elem, attr)

  def floki_response(conn, code \\ 200) do
    assert {:ok, html} = Floki.parse_document(html_response(conn, code))
    html
  end

  defp do_live(conn, nil), do: live(conn)
  defp do_live(conn, path) when is_binary(path), do: live(conn, path)
  defp do_live(conn, path), do: live(conn, Bonfire.Common.URIs.path(path))

  def floki_live(%Plug.Conn{} = conn \\ conn(), path \\ nil) do
    assert {:ok, view, html} = do_live(conn, path)
    assert {:ok, doc} = Floki.parse_document(html)
    {view, doc}
  end

  def floki_redirect(%Plug.Conn{} = conn \\ conn(), path \\ nil) do
    assert {:error, {:live_redirect, %{to: to}}} = do_live(conn, path)
    to
  end

  def floki_click(conn_or_view \\ conn(), path_or_value \\ %{}, value \\ %{})

  def floki_click(%Plug.Conn{} = conn, path, value) do
    {view, _doc} = floki_live(conn, path)
    floki_click(view, value)
  end

  def floki_click(view, value, _) do
    assert {:ok, doc} = Floki.parse_fragment(render_click(view, value))
    doc
  end

  def floki_submit(
        conn_or_view \\ conn(),
        path_or_event,
        event_or_value \\ %{},
        value \\ %{}
      )

  def floki_submit(%Plug.Conn{} = conn, path, event, value) do
    {view, _doc} = floki_live(conn, path)
    floki_submit(view, event, value)
  end

  def floki_submit(view, event, value, _) do
    assert {:ok, doc} = Floki.parse_fragment(render_submit(view, event, value))
    doc
  end

  def assert_has_text(session, selector \\ "div", text, opts \\ []) do
    PhoenixTest.assert_has(session, selector, opts ++ [text: text])
  end

  def refute_has_text(session, selector \\ "div", text, opts \\ []) do
    PhoenixTest.refute_has(session, selector, opts ++ [text: text])
  end

  @count_condition_keys [:count, :greater_than, :greater_or_equal, :less_than, :less_or_equal]

  def assert_has_count(session, selector, opts \\ []) do
    if not Enum.any?(@count_condition_keys, &Keyword.has_key?(opts, &1)) do
      raise ArgumentError,
            "assert_has_count needs one of #{inspect(@count_condition_keys)}, got: #{inspect(opts)}"
    end

    # the conditions other than :count are ours to check, so only pass PhoenixTest the options it knows, with an impossible :count to make it report the number found
    PhoenixTest.assert_has(
      session,
      selector,
      opts |> Keyword.drop(@count_condition_keys -- [:count]) |> Keyword.put_new(:count, 99999)
    )
  rescue
    e ->
      warn(e, "Assert failed")

      case Regex.run(~r/But found (\d+):/, Exception.message(e)) do
        [_, number] ->
          if String.to_integer(number)
             # |> IO.inspect(label: "found")
             |> assert_count_conditions(Enum.into(opts, %{})),
             do: session

        _ ->
          false
      end || reraise(e, __STACKTRACE__)
  end

  defp assert_count_conditions(found, opts) do
    Enum.all?(opts, fn
      {:count, expected} ->
        assert(found == expected, "Expected count: #{expected}, but found: #{found}")

      {:greater_than, expected} ->
        assert(found > expected, "Expected count greater than #{expected}, but found: #{found}")

      {:greater_or_equal, expected} ->
        assert(
          found >= expected,
          "Expected count greater than or equal to #{expected}, but found: #{found}"
        )

      {:less_than, expected} ->
        assert(found < expected, "Expected count less than #{expected}, but found: #{found}")

      {:less_or_equal, expected} ->
        assert(
          found <= expected,
          "Expected count less than or equal to #{expected}, but found: #{found}"
        )

      _ ->
        true
    end)
  end

  def assert_has_or(session, selector, opts \\ [], fun) do
    PhoenixTest.assert_has(session, selector, opts)
  rescue
    e ->
      error(e, "Assert failed")
      fun.(session)
  end

  def refute_has_or(session, selector, opts \\ [], fun) do
    PhoenixTest.refute_has(session, selector, opts)
  rescue
    e ->
      error(e, "Assert failed")
      fun.(session)
  end

  def assert_has_or_open_browser(session, selector, opts \\ []) do
    PhoenixTest.assert_has(session, selector, opts)
  rescue
    e ->
      PhoenixTest.open_browser(session)
      reraise e, __STACKTRACE__
  end

  def refute_has_or_open_browser(session, selector, opts \\ []) do
    PhoenixTest.refute_has(session, selector, opts)
  rescue
    e ->
      PhoenixTest.open_browser(session)
      reraise e, __STACKTRACE__
  end

  @doc """
  Writes the page as it stands to a file, and returns the session so a pipeline carries on.

  For working out why a selector matched nothing: `open_browser/1` wants a display and leaves nothing behind to grep, while a file on disk can be searched by the next command. Drop the call once the answer is in hand.
  """
  def save_page_html(session, path \\ "/tmp/bonfire-test-page.html") do
    # what the driver hands back is parsed rather than a string, and it is the parsed form the assertions search, so this writes the same thing they see
    File.write!(path, PhoenixTest.Html.raw(PhoenixTest.Driver.render_html(session)))
    session
  end
end
