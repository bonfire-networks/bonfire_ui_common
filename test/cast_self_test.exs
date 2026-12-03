defmodule Bonfire.UI.Common.CastSelfTest do
  @moduledoc """
  `cast_self/2` sets assigns for the current account and/or user through PubSub, and falls back to setting them in the current view only when the socket has neither (a guest), so that a guest's assigns are never broadcast.
  """
  use ExUnit.Case, async: true
  @moduletag :ui

  alias Bonfire.UI.Common

  defp socket_with(assigns) do
    %Phoenix.LiveView.Socket{assigns: Map.merge(%{__changed__: %{}}, assigns)}
  end

  test "with a user in the socket, it sets the assign and does not send it to the view itself" do
    socket = socket_with(%{current_user: %{id: "01J7MTWQXXXXXXXXXXXXXXXXXX"}})

    assert %{assigns: %{cast_self_test_key: %{a: 1}}} =
             Common.cast_self(socket, cast_self_test_key: %{a: 1})

    refute_received {:assign, _}
  end

  test "with no account or user (a guest), it sets the assign locally and sends it to the view itself" do
    assert %{assigns: %{cast_self_test_key: %{a: 1}}} =
             Common.cast_self(socket_with(%{}), cast_self_test_key: %{a: 1})

    assert_received {:assign, [cast_self_test_key: %{a: 1}]}
  end
end
