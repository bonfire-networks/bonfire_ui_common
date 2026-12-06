defmodule Bonfire.UI.Common.LiveExampleLive do
  @moduledoc """
  Shows the real component of an examples module, with the fake data of one of its examples, in a page such as a guide (see `Bonfire.Common.Docs.example_parts/1`). The same examples module feeds the dev component catalogue at `/storybook`.

  Clicks change only this copy, in memory: the component's events come here (as its `event_target`) and go to the examples module's `handle_event/3` when it has one, which returns the new attributes. It is a plain `Phoenix.LiveComponent`, not Bonfire's `:live_component`, whose event router would pass events such as `edit_verb_value` to the real handlers.
  """
  use Phoenix.LiveComponent

  # `assign_new`, so a re-render of the page keeps the state the reader clicked to
  def update(%{examples: examples, example: example_id} = assigns, socket) do
    {:ok,
     socket
     |> assign(id: assigns.id, examples: examples)
     |> assign_new(:attributes, fn -> example_attributes(examples, example_id) end)}
  end

  def handle_event(event, params, %{assigns: %{examples: examples}} = socket) do
    if function_exported?(examples, :handle_event, 3) do
      {:noreply,
       assign(socket, attributes: examples.handle_event(event, params, socket.assigns.attributes))}
    else
      {:noreply, socket}
    end
  end

  def render(assigns) do
    ~H"""
    <div id={@id} data-role="live_example">
      {@examples.function().(component_assigns(@attributes, @myself))}
    </div>
    """
  end

  # called as a function, not from HEEx, so it needs the `__changed__` key HEEx would add (nil: no change tracking)
  defp component_assigns(attributes, myself),
    do: Map.merge(attributes, %{event_target: myself, __changed__: nil})

  defp example_attributes(examples, example_id) do
    case Enum.find(examples.examples(), &(to_string(&1.id) == to_string(example_id))) do
      %{attributes: attributes} -> attributes
      nil -> %{}
    end
  end
end
