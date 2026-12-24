defmodule Bonfire.UI.Common.PersistentLiveTest do
  use ExUnit.Case, async: true

  @moduletag :ui

  alias Bonfire.UI.Common.PersistentLive

  test "forwards the outer page and selected tab to sticky navigation" do
    assigns = %{
      __context__: %{sticky: true},
      page: "profile",
      selected_tab: :followers
    }

    assert PersistentLive.maybe_send_assigns(assigns)

    assert_receive {:assign_persistent_self, %{page: "profile", selected_tab: :followers}}
  end

  test "a page without a selected tab clears the previous page's" do
    assert PersistentLive.maybe_send_assigns(%{__context__: %{sticky: true}, page: "events"})

    assert_receive {:assign_persistent_self, %{page: "events", selected_tab: nil}}
  end

  test "an update without a page leaves the selected tab alone" do
    assert PersistentLive.maybe_send_assigns(%{__context__: %{sticky: true}})

    assert_receive {:assign_persistent_self, assigns}
    refute Map.has_key?(assigns, :selected_tab)
  end
end
