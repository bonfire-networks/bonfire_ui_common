defmodule Bonfire.UI.Common.OpenModalLive do
  @moduledoc """
  The classic **modal**
  """
  use Bonfire.UI.Common.Web, :stateful_component

  @guest_allowed_events ~w(open toggle close)
  alias Bonfire.UI.Common.ReusableModalLive

  # @default_modal_id "modal"

  @doc """
  The open button's click: in modal mode, remember the focused element first (`JS.push_focus`) so
  `ReusableModalLive.close_js/3` can give focus back to it on close. The inline expander has no
  close step to pop it, so it only sends the event. No event (a plain link opener) renders no click binding, as before.
  """
  def open_js(nil, _myself, _mode), do: nil
  def open_js(event, myself, :expander), do: Phoenix.LiveView.JS.push(event, target: myself)

  def open_js(event, myself, _mode) do
    Phoenix.LiveView.JS.push_focus()
    |> Phoenix.LiveView.JS.push(event, target: myself)
  end

  @doc "The title of the button used to open the modal. Only used if no `open_btn` slot is passed."
  prop open_btn_text, :string, default: nil

  prop open_modal_wrapper_class, :css_class, default: "w-full open_modal_wrapper flex h-full"

  @doc "The accessible label for the button. Falls back to title_text if not provided."
  prop open_btn_aria_label, :string, default: nil

  @doc "If the modal is a preview of an image, set this to true."
  prop image_preview, :boolean, default: false

  @doc "The title of the modal. Only used if no `title` slot is passed."
  prop title_text, :string, default: nil

  @doc "The classes of the title of the modal"
  prop title_class, :css_class, default: "font-bold text-base flex-1 modal-title"

  prop main_wrapper_class, :css_class, default: "w-full"
  prop open_btn_wrapper_class, :css_class, default: ""
  @doc "The classes of the open button for the modal. Only used if no `open_btn` slot is passed."
  prop open_btn_class, :css_class, default: ""

  prop open_btn_opts, :any, default: []

  @doc "Optional link on the open btn."
  prop href, :string, default: nil

  @doc "Optional JS hook on the open btn."
  prop open_btn_hook, :string, default: nil

  prop click_open_event, :string, default: "open"

  @doc "The classes of the modal wrapper."
  prop wrapper_class, :css_class, default: nil

  prop without_form, :boolean, default: false

  @doc "The classes of the modal"
  prop modal_class, :css_class, default: ""

  @doc "The classes around the action/submit button(s) on the modal"
  prop action_btns_wrapper_class, :css_class, default: nil

  @doc "The classes of the close/cancel button on the modal. Only used if no `close_btn` slot is passed."
  prop cancel_btn_class, :css_class, default: "btn btn-outline btn-sm"

  prop cancel_label, :string, default: nil

  @doc "Force modal to be open"
  prop show, :boolean, default: false

  @doc "How to reveal the content: `:modal` dispatches to the modal singleton (default), `:expander` expands it inline (accordion-style) below the open button. Combine `:expander` with `click_open_event=\"toggle\"`."
  prop mode, :atom, default: :modal, values: [:modal, :expander]

  @doc "The classes of the inline content container when using the `:expander` mode"
  prop expander_wrapper_class, :css_class, default: nil

  @doc "Attributes for the form that wraps the modal (there's no form without any), with atom keys, eg. `%{\"phx-submit\": \"Bonfire.Tag:tag\"}`"
  prop form_opts, :map, default: %{}

  @doc "Optional prop to hide the header at the top of the modal"
  prop no_header, :boolean, default: false

  @doc "Optional prop to hide the actions at the bottom of the modal"
  prop no_actions, :boolean, default: false

  prop no_backdrop, :boolean, default: false

  @doc "For a guest (no LiveView socket), render the modal in the page (`Bonfire.UI.Common.InlineModalLive`) rather than nothing. Its content is in every guest page that has it, so use it for light content; content that needs the socket (events, lazy-loaded components) won't work in it. Needs the hook in `bonfire_basic.js`."
  prop enable_fallback, :boolean, default: false

  @doc """
  Optional prop to make the modal wider
  """
  prop xl, :boolean, default: false

  @doc "The classes of the title of the modal"
  prop reusable_modal_component, :atom, default: ReusableModalLive

  @doc "The ID of this instance of the modal"
  prop reusable_modal_id, :string, default: nil

  @doc """
  Additional assigns to pass on to the modal component
  """
  prop modal_assigns, :any, default: []

  @doc """
  Additional assigns to send up to the top-level LiveView
  """
  prop root_assigns, :any, default: []

  @doc """
  Additional attributes to add onto the modal wrapper
  """
  prop opts, :keyword, default: []

  prop autocomplete, :list, default: []

  # prop value, :any, default: nil
  data value, :any, default: nil

  # Internal open state for the `:expander` mode. Must be `data` (not the `show` prop): parent re-renders re-apply prop defaults (see Surface.build_assigns/6), which would collapse the expander e.g. whenever applying its content updates the parent.
  data expander_open, :boolean, default: false

  @doc """
  Slot for the contents of the modal, title, buttons...
  """
  slot title
  slot action_btns
  slot cancel_btn
  slot default, arg: [autocomplete: :list, value: :any]

  @doc """
  Slot for the button that opens the modal
  """
  slot open_btn, arg: [autocomplete: :list, value: :any, show: :boolean]

  def open(reusable_modal_id \\ nil) do
    debug("open!")
    ReusableModalLive.set([show: true], reusable_modal_id)
  end

  def close(reusable_modal_id \\ nil) do
    debug("close!")

    ReusableModalLive.set(
      [show: false] ++ ReusableModalLive.default_assigns(),
      reusable_modal_id
    )
  end

  # What this opener gives the shared modal, over the modal's defaults: the modal keeps what an earlier opener put there (a slot, a component) unless this one replaces it, as a modal closed by anything but `close/1` is not reset.
  defp open_assigns(socket),
    do: Map.merge(Map.new(ReusableModalLive.default_assigns()), Map.new(assigns(socket)))

  # Default event handlers

  def handle_event(
        "open",
        %{
          "previous_scroll" => previous_scroll,
          "previous_url" => previous_url
        },
        socket
      ) do
    debug("open!")

    socket =
      socket
      |> assign(
        show: true,
        hide_main: true,
        show_extra: false,
        previous_url: previous_url,
        previous_scroll: previous_scroll
      )

    # copy all of this component's assigns to the reusable modal (including slots!). Sent before
    # `hide_main` so the content ships first; the client hook already hid the page.
    ReusableModalLive.set(open_assigns(socket))

    send_self(hide_main: true)

    {:noreply, socket}
  end

  def handle_event("open", _, socket) do
    debug("open!")

    socket =
      assign(socket,
        show: true
      )

    # copy all of this component's assigns to the reusable modal (including slots!)
    ReusableModalLive.set(open_assigns(socket))

    {:noreply, socket}
  end

  # Expander mode: toggle inline visibility, no modal singleton involved
  def handle_event("toggle", _, socket) do
    {:noreply, assign(socket, expander_open: !e(assigns(socket), :expander_open, false))}
  end

  def handle_event("close", _, socket) do
    close(ReusableModalLive.modal_id(assigns(socket)))
    {:noreply, socket}
  end

  def handle_event("set_value", %{"value" => value}, socket) do
    close(ReusableModalLive.modal_id(assigns(socket)))

    {:noreply, socket |> assign(:value, value)}
  end
end
