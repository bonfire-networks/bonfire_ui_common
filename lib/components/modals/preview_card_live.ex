defmodule Bonfire.UI.Common.PreviewCardLive do
  @moduledoc """
  A card for something listed outside a feed (eg. in a widget or a list of events), which opens in the preview when clicked, as a post in a feed does. So does a link inside it to where the card leads, eg. its title (the hook takes those from LiveView), while its other links work as usual.

  It opens in the component the thread preview's assigns name, or in `modal_component` if given. Guests, and instances where there's no such component or it isn't enabled, have nothing to preview it in, so a click on the card goes to its page.

  Hand over only what the card renders: what the preview shows besides is loaded when it opens.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  prop object, :any, required: true
  prop activity, :any, default: nil
  @doc "The DOM id, which the click hook needs."
  prop card_id, :string, required: true
  @doc "The title of the preview."
  prop title_text, :string, default: nil
  @doc "The card's `data-role`."
  prop role, :string, default: nil
  prop tabindex, :string, default: nil
  prop class, :css_class, default: nil
  @doc "The component to preview it in, instead of the thread."
  prop modal_component, :atom, default: nil

  slot default, required: true

  @doc "Where the card leads, or nil if the object has no page, in which case it isn't clickable."
  def card_permalink(object) do
    case path(object, [], preload_if_needed: false) do
      permalink when is_binary(permalink) -> "#{permalink}#"
      _ -> nil
    end
  end

  @doc "What the preview modal is handed when the card is clicked, or nil when there's nothing to preview it in."
  def preview_assigns(object, activity, permalink, modal_component, context) do
    if current_user_id(context) do
      assigns =
        object
        |> thread_assigns(activity, permalink)
        |> override_component(modal_component)

      component = assigns[:modal_component]

      if component && module_enabled?(component, context), do: assigns
    end
  end

  defp override_component(assigns, nil), do: assigns

  defp override_component(assigns, component),
    do:
      Keyword.merge(assigns,
        modal_component: component,
        # only LiveComponents define `__live__/0`
        modal_component_stateful?:
          Code.ensure_loaded?(component) and function_exported?(component, :__live__, 0)
      )

  # built by `ActivityLive`, so it can't drift from how the same modal opens from a feed. Without it, only what a given `modal_component` needs
  defp thread_assigns(object, activity, permalink) do
    object_id = id(object)
    replied = e(activity, :replied, nil) || e(object, :replied, nil)
    thread_id = e(replied, :thread_id, nil) || id(e(replied, :thread, nil))

    maybe_apply(
      Bonfire.UI.Social.ActivityLive,
      :thread_preview_modal_assigns,
      [
        thread_id,
        object_id,
        id(activity) || object_id,
        activity,
        object,
        e(replied, :reply_to, nil)
      ],
      fallback_return: [object: object, object_id: object_id, show: true, loaded: true]
    ) ++
      [
        post_id: thread_id || object_id,
        current_url: permalink,
        cw: false
      ]
  end
end
