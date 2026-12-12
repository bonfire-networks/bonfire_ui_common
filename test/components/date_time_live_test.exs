defmodule Bonfire.UI.Common.DateTimeLiveTest do
  @moduledoc "A moment as the server writes it, with the `<time>`/`data-*` attributes the hook reads to keep it right in the browser."
  use Bonfire.UI.Common.ConnCase, async: true
  @moduletag :ui

  alias Bonfire.UI.Common.DateTimeLive

  defp render_date(assigns) do
    Phoenix.LiveViewTest.render_component(
      &DateTimeLive.render/1,
      Map.merge(%{__context__: %{}}, Map.new(assigns))
    )
    |> Floki.parse_fragment!()
  end

  describe ":relative (the default)" do
    test "a past moment reads as ago, with the date and hook the browser updates it by" do
      date = DateTime.add(DateTime.utc_now(), -3 * 3600, :second)
      html = render_date(date: date)

      assert [span] = Floki.find(html, "span[data-format=relative]")
      assert Floki.text(span) =~ "ago"
      assert [iso] = Floki.attribute(span, "data-date")
      assert {:ok, _, _} = DateTime.from_iso8601(iso)
      assert [hook] = Floki.attribute(span, "phx-hook")
      assert hook =~ "Bonfire.UI.Common.DateTimeLive"
    end

    test "a future moment reads as in, not ago" do
      date = DateTime.add(DateTime.utc_now(), 3 * 3600 + 60, :second)
      html = render_date(date: date)

      assert [span] = Floki.find(html, "span[data-format=relative]")
      text = Floki.text(span)
      assert text =~ ~r/^in /i
      refute text =~ "ago"
    end

    test "with no date, the date of the activity's id is used, as for a post's timestamp" do
      id = Needle.UID.generate(Bonfire.Data.Social.Post)
      html = render_date(activity_id: id)

      assert [span] = Floki.find(html, "span[data-format=relative]")
      assert Floki.attribute(span, "data-date") != []
    end
  end

  describe ":date and :datetime" do
    test ":datetime writes the time where the given zone is, with its offset, and the zone for the hook" do
      html =
        render_date(date: ~U[2030-06-01 22:30:00Z], format: :datetime, timezone: "Europe/Rome")

      assert [time] = Floki.find(html, "time[data-format=datetime]")
      assert Floki.text(time) =~ ~r/^Sun, Jun 2, 2030 · 12:30.AM \(GMT\+2\)$/u
      assert Floki.attribute(time, "datetime") == ["2030-06-01T22:30:00Z"]
      assert Floki.attribute(time, "data-timezone") == ["Europe/Rome"]
      assert [hook] = Floki.attribute(time, "phx-hook")
      assert hook =~ "Bonfire.UI.Common.DateTimeLive"
    end

    test "the viewer's hour cycle is in the text and in data-hour-cycle for the hook" do
      user = Bonfire.Me.Fake.fake_user!(Bonfire.Me.Fake.fake_account!())

      assert {:ok, _} =
               Bonfire.Common.Settings.put([:ui, :hour_cycle], :h24,
                 current_user: user,
                 scope: :user
               )

      user = Bonfire.Common.Repo.maybe_preload(user, :settings, force: true)

      html =
        render_date(
          date: ~U[2030-06-01 16:00:00Z],
          format: :datetime,
          timezone: "Europe/Rome",
          __context__: %{current_user: user}
        )

      assert [time] = Floki.find(html, "time[data-format=datetime]")
      assert Floki.text(time) =~ "18:00"
      assert Floki.attribute(time, "data-hour-cycle") == ["h24"]
    end

    test "with no hour cycle chosen there is no data-hour-cycle, and the browser's locale decides" do
      html =
        render_date(date: ~U[2030-06-01 22:30:00Z], format: :datetime, timezone: "Europe/Rome")

      assert [time] = Floki.find(html, "time[data-format=datetime]")
      assert Floki.attribute(time, "data-hour-cycle") == []
    end

    test ":date writes the day only, and UTC when no zone is given" do
      html = render_date(date: ~U[2030-06-01 22:30:00Z], format: :date)

      assert [time] = Floki.find(html, "time[data-format=date]")
      assert Floki.text(time) == "Sat, Jun 1, 2030 (GMT)"
      assert Floki.attribute(time, "data-timezone") == ["UTC"]
    end

    test "the same instant in another zone changes the text, not the datetime" do
      html =
        render_date(
          date: ~U[2030-06-01 22:30:00Z],
          format: :datetime,
          timezone: "Pacific/Auckland"
        )

      assert [time] = Floki.find(html, "time")
      assert Floki.text(time) =~ ~r/^Sun, Jun 2, 2030 · 10:30.AM \(GMT\+12\)$/u
      assert Floki.attribute(time, "datetime") == ["2030-06-01T22:30:00Z"]
    end
  end
end
