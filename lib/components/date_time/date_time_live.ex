defmodule Bonfire.UI.Common.DateTimeLive do
  @moduledoc """
  A moment, written by the server and kept right in the browser, so it also works on pages with no LiveView (the hook is registered in `bonfire_basic.js`).

  The moment is the `date` prop, else the date an `activity_id` or `object_id` was made (ULIDs hold it). `format`:
  - `:relative` (the default): "3 h ago" for a past moment, "in 3 h" for a future one, kept up to date in the browser. With no `date` given, the viewer's `[:ui, :date_time_format]` setting may choose an absolute format instead, as it does for the timestamps of posts.
  - `:date` and `:datetime`: the day, or the day and time, in the `timezone` prop (an IANA zone, else UTC), followed by that zone's offset. The browser rewrites it in its own zone, with the zone's name, when that differs from `timezone`. Pass the viewer's zone when the server knows it (`client_timezone` in the context), and the browser then leaves the text alone.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "A `DateTime` or an ISO 8601 string"
  prop date, :any, default: nil
  prop format, :atom, default: :relative, values: [:relative, :date, :datetime]
  @doc "The zone the server writes `:date` and `:datetime` in"
  prop timezone, :string, default: nil
  prop date_ago, :any, default: nil
  prop object_id, :any, default: nil
  prop activity_id, :any, default: nil
  prop parent_id, :any, default: nil
  prop class, :css_class, default: nil

  @day "EEE, MMM d, y"

  @doc "How the viewer wants clock times written: `:locale` (the locale's own, the default), `:h12` or `:h24`. Pass it as the `hour_cycle` option of `DatesTimes.time_only/2`, `format_range/3` and `format_time_range/3`."
  def hour_cycle(context) do
    Settings.declare_and_get(
      [
        category: :appearance_language,
        order: 3,
        name: l("Time format"),
        description:
          l("Write times with the 12-hour or the 24-hour clock, or as your language does"),
        scopes: [:user, :instance],
        type: {:enum, [:locale, :h12, :h24]},
        labels: %{
          locale: l("As my language does"),
          h12: l("12-hour (6:00 PM)"),
          h24: l("24-hour (18:00)")
        }
      ],
      [:ui, :hour_cycle],
      :locale,
      context
    )
    |> case do
      cycle when cycle in [:h12, "h12"] -> :h12
      cycle when cycle in [:h24, "h24"] -> :h24
      _ -> :locale
    end
  end

  @doc "The value of `data-hour-cycle`, which the hook gives to `Intl.DateTimeFormat` as `hourCycle`: nil (the attribute is left out) when the browser's locale decides."
  def hour_cycle_attr(:h12), do: "h12"
  def hour_cycle_attr(:h24), do: "h24"
  def hour_cycle_attr(_), do: nil

  @doc "The moment to show: the `date` prop, else the date the activity or object was made, else nil."
  def date_time(nil, activity_id, object_id),
    do: DatesTimes.to_date_time(activity_id || object_id)

  def date_time(date, _activity_id, _object_id), do: DatesTimes.to_date_time(date)

  @doc "What to show: the prop's `format`, or, for the timestamp of an activity (no `date` prop), the viewer's setting (`:relative` or one of `DatesTimes.available_format_keys/0`)."
  def display_format(nil, :relative, context), do: date_format(context)
  def display_format(_date, format, _context), do: format

  @doc "How the viewer chose to show the date of activities: `:relative`, or one of `date_format_options/1`."
  def date_format(context) do
    Settings.declare_and_get(
      [
        category: :appearance_language,
        order: 4,
        name: l("Date format"),
        description: l("Select how to display the date/time of activities"),
        scopes: [:user, :instance],
        type: {:enum_from_fun, {__MODULE__, :date_format_options}},
        # the formats are atoms (`{#match :relative}` in the template), which a select posts as text
        stored_as: :atom
      ],
      [:ui, :date_time_format],
      :relative,
      context: context
    )
  end

  @doc "The date formats to choose from, as `{format, label}` options: relative, then those of CLDR for the current locale (`Bonfire.Common.DatesTimes.available_formats/2`), which are only known at runtime."
  def date_format_options(_context \\ nil),
    do: Keyword.merge([relative: l("Relative")], DatesTimes.available_formats())

  @doc "The server's text for `:date` and `:datetime`: the moment where `timezone` is, with that zone's offset."
  def absolute_text(date_time, format, timezone, hour_cycle \\ :locale) do
    wall = DatesTimes.wall_time(date_time, timezone)
    day = DatesTimes.format(wall.local, format: @day)

    text =
      if format == :date,
        do: day,
        else: "#{day} · #{DatesTimes.time_only(wall.local, hour_cycle: hour_cycle)}"

    "#{text} (#{DatesTimes.offset_label(wall)})"
  end

  @doc "The server's text for `:relative`: \"3 h ago\" or \"in 3 h\"."
  def relative_text(date_time, date_ago), do: date_ago || DatesTimes.relative_date(date_time)

  # logs the unknown format setting, and formats with the default one
  def format_with_default(date_time, format) do
    error(format, "invalid format in settings")
    DatesTimes.format(date_time)
  end
end
