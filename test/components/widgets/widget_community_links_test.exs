defmodule Bonfire.UI.Common.WidgetCommunityLinksTest do
  @moduledoc "The Community links widget as guests get it, on the static render of its embed, which every flavour serves whatever its homepage is."
  use Bonfire.UI.Common.ConnCase, async: false

  test "lists the community links as configured, without guessed descriptions" do
    Process.put([:bonfire, :ui, :theme, :instance_welcome, :links], [
      {"About Bonfire", "https://bonfirenetworks.org/"},
      {"Community handbook", "https://example.org/handbook"}
    ])

    conn()
    |> get_conn_render("/embed/widget/community_links?cache=skip")
    # the host only as a tooltip
    |> assert_has(
      "#community-links a[href='https://bonfirenetworks.org/'][target='_blank'][rel=noopener]",
      text: "About Bonfire"
    )
    |> assert_has(
      "#community-links a[href='https://example.org/handbook'][title='example.org']",
      text: "Community handbook"
    )
    |> refute_has("#community-links", text: "Discover the platform behind this community")
  end

  test "hides the community links when none are configured" do
    Process.put([:bonfire, :ui, :theme, :instance_welcome, :links], [])

    conn()
    |> get_conn_render("/embed/widget/community_links?cache=skip")
    # the page did render, with nothing in it
    |> assert_has("[data-role=embed_widget]")
    |> refute_has("#community-links")
  end
end
