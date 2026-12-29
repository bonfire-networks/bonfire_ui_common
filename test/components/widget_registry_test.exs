defmodule Bonfire.UI.Common.WidgetRegistryTest do
  @moduledoc "What `declare_widget` records for each widget, which is what places and their settings are built from."
  use ExUnit.Case, async: true

  # bucket this into the ui CI leg: bare `ExUnit.Case` skips the tag the extension case templates apply
  @moduletag :ui

  alias Bonfire.UI.Common.WidgetModule

  @dashboard_main_ids [
    :welcome,
    :instance_pinned,
    :trending_discussions,
    :polls_closing_soon,
    :suggested_profiles
  ]

  defp declared, do: Enum.reject(WidgetModule.widgets(), &is_nil/1)
  defp by_id(id), do: Enum.find(declared(), &(&1.id == id))

  test "every declared widget says what places and settings need, with defaults" do
    assert [_ | _] = declared()

    for widget <- declared() do
      assert is_atom(widget.id) and not is_nil(widget.id), "#{inspect(widget.module)} has no id"
      assert is_binary(widget.name)
      assert widget.width in [:narrow, :wide, :any]
      assert is_boolean(widget.current_user_required)
      assert is_boolean(widget.embeddable)
      assert is_list(widget.props)
    end
  end

  test "ids are unique, as settings and places key on them" do
    ids = Enum.map(declared(), & &1.id)
    assert ids == Enum.uniq(ids)
  end

  test "the dashboard's main-area widgets are all declared" do
    ids = Enum.map(declared(), & &1.id)

    for id <- @dashboard_main_ids do
      assert id in ids, "#{inspect(id)} is not declared"
    end
  end

  test "a widget only for signed-in people says so, and isn't embeddable by default" do
    assert %{
             module: Bonfire.UI.Social.WidgetTrendingDiscussionsLive,
             current_user_required: true,
             embeddable: false,
             width: :any
           } = by_id(:trending_discussions)
  end

  test "a widget that doesn't declare a width fits the main area or a sidebar" do
    assert %{width: :any} = by_id(:welcome)
    assert %{width: :any} = by_id(:community_rules)
  end

  test "the widgets made for the dashboard's sidebar are declared narrow, and are there for the right people" do
    assert %{module: Bonfire.Tag.Web.WidgetTagsLive, width: :narrow} = by_id(:popular_topics)

    assert %{module: Bonfire.UI.Social.WidgetTrendingLinksLive, width: :narrow} =
             by_id(:trending_links)

    assert %{module: Bonfire.UI.Me.WidgetHighlightUsersLive, width: :narrow} =
             by_id(:recent_users)

    assert %{
             module: Bonfire.UI.Common.WidgetGettingStartedLive,
             width: :narrow,
             current_user_required: true
           } = by_id(:getting_started)
  end

  # no longer narrow since bonfire_articles 2744588: it fits the main area too
  test "Recent articles fits either area, for signed-in people, with its declared props" do
    assert %{
             module: Bonfire.UI.Articles.WidgetRecentArticlesLive,
             width: :any,
             current_user_required: true,
             props: props
           } = by_id(:recent_articles)

    assert props[:limit] == 5
    assert props[:image_position] == :bottom
    assert is_binary(props[:widget_title])
  end

  test "a widget guests can see is embeddable by default, and keeps its declared props" do
    assert %{
             module: Bonfire.UI.Reactions.PinnedCarouselLive,
             current_user_required: false,
             embeddable: true,
             width: :wide,
             props: props
           } = by_id(:instance_pinned)

    assert props[:hide_empty] == true
  end

  test "Who to follow is only for signed-in people, so guests' places don't offer it" do
    assert %{current_user_required: true} = by_id(:suggested_profiles)
  end

  test "the moderators widget is one widget, for everyone" do
    assert %{module: Bonfire.UI.Me.WidgetModsLive, current_user_required: false} = by_id(:mods)
  end

  test "the guest home's groups, rules and community links are declared, for everyone" do
    # not every flavour has these two extensions
    if Bonfire.Common.Extend.extension_enabled?(:bonfire_ui_groups) do
      assert %{module: Bonfire.UI.Groups.WidgetGroupsCarouselLive, width: :wide} = by_id(:groups)
    end

    if Bonfire.Common.Extend.extension_enabled?(:bonfire_community_rules) do
      assert %{module: Bonfire.CommunityRules.Web.WidgetRulesLive, current_user_required: false} =
               by_id(:community_rules)
    end

    assert %{module: Bonfire.UI.Common.WidgetCommunityLinksLive, current_user_required: false} =
             by_id(:community_links)
  end

  test "the guest home's introduction is declared, and the instance facts are not a widget of their own" do
    assert %{module: Bonfire.UI.Me.WidgetIntroLive, width: :wide} = by_id(:intro)
    refute by_id(:instance_facts)
  end

  test "the feed is one widget, full width, for everyone" do
    assert %{
             module: Bonfire.UI.Social.WidgetFeedLive,
             name: "Feed",
             width: :wide,
             current_user_required: false
           } = by_id(:feed)
  end

  test "the welcome widget is for everyone" do
    assert %{current_user_required: false} = by_id(:welcome)
  end

  # a disabled widget module is skipped when listing, rather than called to find out it is disabled and logged about
  test "a disabled widget is left out of the list, with no notice about its module" do
    Process.put(
      [:bonfire_ui_social, Bonfire.UI.Social.WidgetTrendingDiscussionsLive, :modularity],
      :disabled
    )

    log =
      ExUnit.CaptureLog.capture_log([level: :warning], fn ->
        refute Enum.any?(declared(), &(&1.id == :trending_discussions))
        assert by_id(:welcome)
      end)

    # capture_log also picks up other async tests' processes, so match this module's notice only
    refute log =~ "#{inspect(Bonfire.UI.Social.WidgetTrendingDiscussionsLive)} is not available"
  end

  describe "custom widgets" do
    alias Bonfire.UI.Common.Widgets

    # Config.get reads these per test process
    defp put_custom(custom),
      do: Process.put([:bonfire_ui_common, Bonfire.UI.Common.Widgets, :custom], custom)

    test "an admin's custom widget is in the registry next to the declared ones, rendered as markdown text" do
      put_custom(%{text: %{title: "Start here", text: "Read **the guide**"}})

      assert %{
               id: :custom_text,
               name: "Start here",
               module: Bonfire.UI.Common.WidgetTextLive,
               width: :any,
               current_user_required: false,
               embeddable: true,
               props: props
             } = Enum.find(Widgets.registry(), &(&1.id == :custom_text))

      assert props[:widget_title] == "Start here"
      assert props[:text] == "Read **the guide**"

      assert Enum.find(Widgets.registry(), &(&1.id == :trending_discussions)),
             "the declared widgets are still there"
    end

    test "each custom widget goes by its own title, or the start of its text without one" do
      put_custom(%{
        "a1" => %{title: "Start here", text: "Read **the guide**"},
        "b2" => %{title: nil, text: "Say **hello**\n\nThen look around"},
        # as saved before the title's key was declared
        "c3" => %{title: :rules, text: "Be kind"}
      })

      assert %{custom_a1: "Start here", custom_b2: "Say hello", custom_c3: "rules"} =
               Map.new(Widgets.custom(), &{&1.id, &1.name})
    end

    test "a custom widget's id does not become an atom, and pages still offer it with what was saved for it" do
      slug = Base.encode16(:crypto.strong_rand_bytes(6), case: :lower)
      id = "custom_" <> slug
      place = Bonfire.UI.Common.WidgetRegistryTest.SomePageLive

      put_custom(%{slug => %{title: "Fresh", text: "Hello"}})

      # not a real page, so let Config say which app its keys are under
      put_place = fn key, value ->
        [place, key] |> Bonfire.Common.Config.keys_tree() |> Process.put(value)
      end

      put_place.(:widgets, main: [:welcome])

      offered = fn ->
        {place, :main} |> Widgets.offered(nil) |> Enum.find(&(&1.name == "Fresh"))
      end

      assert %{id: ^id, included: false} = offered.()

      put_place.(:include, %{id => true})
      assert %{id: ^id, included: true} = offered.()

      assert_raise ArgumentError, fn -> String.to_existing_atom(id) end
    end

    test "a custom widget can be wide" do
      put_custom(%{text: %{title: "Start here", text: "Hello", width: :wide}})

      assert %{width: :wide} = Enum.find(Widgets.registry(), &(&1.id == :custom_text))
    end

    test "a custom widget can be for a sidebar only" do
      put_custom(%{text: %{title: "Start here", text: "Hello", width: "narrow"}})

      assert %{width: :narrow} = Enum.find(Widgets.registry(), &(&1.id == :custom_text))
    end

    test "a custom widget with no text isn't offered anywhere" do
      put_custom(%{text: %{title: "Start here", text: ""}})
      assert Widgets.custom() == []

      put_custom(nil)
      assert Widgets.custom() == []
    end
  end
end
