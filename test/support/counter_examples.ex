defmodule Bonfire.UI.Common.Test.CounterExamples do
  @moduledoc "An examples module for tests of live examples in docs: a counter button, its examples, and the click that adds one."
  use Phoenix.Component

  def counter(assigns) do
    ~H"""
    <button phx-click="add_one" phx-target={@event_target}>
      Add one <span data-role="count">{@count}</span>
    </button>
    """
  end

  def function, do: &counter/1

  def examples, do: [%{id: :zero, description: "Starts at zero", attributes: %{count: 0}}]

  def handle_event("add_one", _params, attributes), do: Map.update!(attributes, :count, &(&1 + 1))
end
