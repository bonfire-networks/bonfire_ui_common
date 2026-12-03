defmodule Bonfire.UI.Common.ReusableModalLive do
  use Bonfire.UI.Common.Web, :stateful_component

  @guest_allowed_events ~w(close close-key prompt_external_link)
  alias Bonfire.UI.Common.ReusableModalLive

  @moduledoc """
  The classic **modal**
  """

  @default_modal_id "modal"

  @doc """
  The client side of closing: send `event` to the modal, then give keyboard focus back to the
  element that opened it (`JS.push_focus` in `OpenModalLive`), or to the main content when that
  element is gone or the modal was opened from the server (WCAG 2.4.3).
  """
  def close_js(id, event \\ "close", value \\ %{}) do
    Phoenix.LiveView.JS.push(event, target: "[id='#{id}']", value: value)
    |> Phoenix.LiveView.JS.focus(to: "#main-content")
    |> Phoenix.LiveView.JS.pop_focus()
  end

  # make sure to keep these and the Surface props in sync
  @default_assigns [
    title_text: nil,
    title_class: nil,
    modal_class: "",
    wrapper_class: nil,
    action_btns_wrapper_class: nil,
    cancel_btn_class: nil,
    cancel_label: nil,
    show: false,
    form_opts: %{},
    no_actions: false,
    no_header: false,
    no_backdrop: false,
    overflow: false,
    image_preview: false,
    xl: false,
    modal_assigns: [],
    opts: [],
    autocomplete: [],
    default: nil,
    open_btn: nil,
    action_btns: nil,
    cancel_btn: nil,
    title: nil,
    close_motion: :animated,
    close_token: nil
  ]

  @doc "The title of the modal. Only used if no title slot is passed."
  prop title_text, :string, default: nil

  @doc "If the modal is a preview of an image, set this to true."
  prop image_preview, :boolean, default: false

  @doc "The classes of the title of the modal"
  prop title_class, :css_class, default: nil

  @doc "The classes of the modal."
  prop modal_class, :css_class, default: ""

  @doc "The classes of the modal wrapper."
  prop wrapper_class, :css_class, default: nil

  @doc "The classes around the action/submit button(s) on the modal"
  prop action_btns_wrapper_class, :css_class, default: nil

  @doc "The classes of the close/cancel button on the modal. Only used if no close_btn slot is passed."
  prop cancel_btn_class, :css_class, default: nil

  prop cancel_label, :string, default: nil

  @doc "Force modal to be open"
  prop show, :boolean, default: false

  # prop no_form, :boolean, default: false

  prop form_opts, :map, default: %{}

  @doc "Optional prop to hide the actions at the bottom of the modal"
  prop no_actions, :boolean, default: false

  @doc "Optional prop to hide the header at the top of the modal"
  prop no_header, :boolean, default: false

  prop no_backdrop, :boolean, default: false
  prop overflow, :boolean, default: false

  @doc """
  Additional assigns to pass on to the optional modal sub-component
  """
  prop modal_assigns, :any, default: []

  @doc """
  Additional attributes to add onto the modal wrapper
  """
  prop opts, :keyword, default: []

  prop autocomplete, :list, default: []

  data value, :any, default: nil
  data close_motion, :atom, default: :animated
  data close_token, :any, default: nil

  @doc """
  Optional prop to make the modal wider
  """
  prop xl, :boolean, default: false

  @doc """
  Slots for the contents of the modal, title, buttons...
  """
  slot open_btn, arg: [autocomplete: :list, value: :any]
  slot action_btns
  slot cancel_btn
  slot title
  slot default, arg: [autocomplete: :list, value: :any]

  def mount(socket) do
    # debug("mounting")
    # need this because ReusableModalLive used in Phoenix HEEX layout doesn't set Surface defaults
    {:ok,
     socket
     |> assign(default_assigns())}
  end

  def update(%{reset_after_close: close_token}, socket) do
    socket =
      if close_token == e(assigns(socket), :close_token, nil) and
           not e(assigns(socket), :show, false) do
        assign(socket, default_assigns())
      else
        socket
      end

    {:ok, socket}
  end

  def update(new_assigns, socket) do
    socket =
      socket
      |> assign(new_assigns)
      |> maybe_reset_close_state(new_assigns)

    {:ok, socket}
  end

  def default_assigns do
    @default_assigns
  end

  def modal_id(assigns) do
    e(assigns, :reusable_modal_id, nil) ||
      if(e(assigns, :__context__, :sticky, nil) || e(assigns, :sticky, nil),
        do: "persistent_modal",
        else: @default_modal_id
      )
  end

  def set(assigns, reusable_modal_id \\ nil, opts \\ []) do
    maybe_set_assigns(
      e(
        assigns,
        :reusable_modal_component,
        ReusableModalLive
      ),
      reusable_modal_id || modal_id(assigns),
      assigns,
      opts
    )

    # case assigns[:root_assigns] do
    #   root_assigns when is_list(root_assigns) and root_assigns !=[] ->
    #     send_self(assigns[:root_assigns])

    #   _ -> nil
    # end
  end

  defp maybe_set_assigns(component, reusable_modal_id, assigns, opts \\ [])

  defp maybe_set_assigns(_component, "media_player_modal", assigns, _opts) do
    # TODO: forward opts (eg for PID)
    # TODO: detect if we're already in the sticky view
    # debug(assigns, "try sending to media player")
    Bonfire.UI.Common.PersistentLive.maybe_send(assigns, {:media_player, assigns})
  end

  defp maybe_set_assigns(component, reusable_modal_id, assigns, opts) do
    # debug(assigns, "try sending to reusable modal")
    maybe_send_update(
      component,
      reusable_modal_id,
      assigns,
      opts
    )
  end

  def handle_event("prompt_external_link", %{"url" => url}, socket) do
    set(
      show: true,
      modal_assigns: [
        modal_component: LinkLive,
        to: url,
        label: url,
        external_link_warnings: true,
        class: "link font-mono"
      ],
      sticky: e(assigns(socket), :__context__, :sticky, nil)
    )

    pid = self()

    apply_task(
      :start_async,
      fn ->
        debug("attempt to unshorten")

        final_url =
          Cache.maybe_apply_cached({Unfurl, :unshorten!}, url, fallback_return: nil)
          |> debug("final_url")

        if final_url != url do
          debug(final_url, "urls are different")

          set(
            [
              show: true,
              modal_assigns: [
                modal_component: LinkLive,
                to: final_url,
                label: "#{url} (redirects to #{final_url})",
                external_link_warnings: true,
                class: "link font-mono"
              ],
              sticky: e(assigns(socket), :__context__, :sticky, nil)
            ],
            nil,
            pid: pid
          )
        end
      end,
      socket: socket,
      id: "unshorten"
    )

    {:noreply, socket}
  end

  def handle_event("close-key", %{"key" => "Escape"} = _attrs, socket) do
    {:noreply, start_close(socket, :instant)}
  end

  def handle_event("close-key", %{"key" => _}, socket) do
    # ignore any other key
    {:noreply, socket}
  end

  def handle_event("close", _, socket) do
    debug(
      "reset all assigns to defaults so they don't accidentally get re-used in a different modal"
    )

    {:noreply, start_close(socket, :animated)}
  end

  defp maybe_reset_close_state(socket, %{show: true}) do
    assign(socket, close_motion: :animated, close_token: nil)
  end

  defp maybe_reset_close_state(socket, _new_assigns), do: socket

  defp start_close(socket, close_motion) do
    close_token = make_ref()
    reset_delay = if close_motion == :instant, do: 50, else: 300

    Phoenix.LiveView.send_update_after(
      __MODULE__,
      [id: socket.assigns.id, reset_after_close: close_token],
      reset_delay
    )

    assign(socket,
      show: false,
      close_motion: close_motion,
      close_token: close_token
    )
  end
end
