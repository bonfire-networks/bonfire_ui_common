defmodule Bonfire.UI.Common.DeclaredSettingLiveTest do
  @moduledoc "Every row a declaration generates carries the anchor a settings search result links to (`#` + `DeclaredSettingLive.dom_id/1`, `Bonfire.UI.Me.SettingsSearchLive`), and a control named for screen readers. See `team-docs/plans/settings-bug-batch-2.md` (A7)."
  use Bonfire.UI.Common.ConnCase, async: true
  use Surface.LiveViewTest

  @moduletag :ui

  alias Bonfire.UI.Common.DeclaredSettingLive

  @keys [:bonfire_ui_common, :test_batch_2, :row]

  defp render_row(declaration, props \\ []) do
    assigns = %{keys: @keys, declaration: declaration, props: Map.new(props)}

    render_surface do
      ~F"""
      <DeclaredSettingLive keys={@keys} declaration={@declaration} {...@props} />
      """
    end
  end

  defp anchor, do: DeclaredSettingLive.dom_id(@keys)

  # no declaration in the app uses `:integer` yet, so only a row rendered here reaches it
  test "a number row has the search anchor and a label naming its input" do
    html = render_row(name: "Rows per page", type: :integer, default: 5)

    assert html =~ ~s(id="#{anchor()}")
    assert html =~ ~r/<label[^>]*for="#{anchor()}"[^>]*>\s*Rows per page/
  end

  test "a float row renders a number input that accepts decimals, within its min" do
    html = render_row(name: "Reuse factor", type: :float, default: 2, min: 1)

    assert html =~ ~r/<input[^>]*id="#{anchor()}"[^>]*>/
    assert html =~ ~r/<input[^>]*type="number"[^>]*>/
    assert html =~ ~s(step="any")
    assert html =~ ~s(min="1")
    assert html =~ ~r/<label[^>]*for="#{anchor()}"[^>]*>\s*Reuse factor/
  end

  test "a number row with a `unit:` shows the unit after its input" do
    html = render_row(name: "Largest file", type: :float, default: 0.5, unit: "MB")

    [{input_at, _}] = Regex.run(~r/<input[^>]*id="#{anchor()}"/, html, return: :index)
    assert [{unit_at, _}] = Regex.run(~r/<span[^>]*>\s*MB\s*<\/span>/, html, return: :index)
    assert unit_at > input_at
  end

  test "control: a number row with no `unit:` shows no unit" do
    html = render_row(name: "Largest file", type: :float, default: 0.5)

    refute html =~ ~r/<span[^>]*>\s*MB\s*<\/span>/
  end

  test "a toggle row with a `label:` shows it as a badge next to its name" do
    html =
      render_row(name: "Keep camera details", type: :boolean, default: false, label: "Privacy")

    assert html =~ ~r/<div[^>]*class="badge[^"]*"[^>]*>\s*Privacy\s*<\/div>/
  end

  test "a select row with a `label:` shows it as a badge" do
    html = render_row(name: "Thread sort", type: {:enum, [:a, :b]}, default: :a, label: "Beta")

    assert html =~ ~r/<div[^>]*class="badge[^"]*"[^>]*>\s*Beta\s*<\/div>/
  end

  @long_labels %{
    a: "Keep private media here, load public media from where it was posted",
    b: "Load all media from where it was posted"
  }

  test "an enum row with an option label over 30 characters renders radios, with its name, description and search anchor" do
    html =
      render_row(
        name: "Remote media",
        description: "Where the media of other servers is kept",
        type: {:enum, [:a, :b]},
        default: :a,
        labels: @long_labels
      )

    assert html =~ ~s(id="#{anchor()}")
    assert html =~ "Remote media"
    assert html =~ "Where the media of other servers is kept"
    assert length(Regex.scan(~r/<input[^>]*type="radio"/, html)) == 2
    assert html =~ "Load all media from where it was posted"
    refute html =~ "<select"
  end

  test "a radios row with nothing saved shows its default as chosen" do
    html =
      render_row(name: "Remote media", type: {:enum, [:a, :b]}, default: :b, labels: @long_labels)

    assert html =~ ~r/<input[^>]*type="radio"[^>]*value="b"[^>]*checked/
    refute html =~ ~r/<input[^>]*type="radio"[^>]*value="a"[^>]*checked/
  end

  test "a boolean row declared `widget: :radios` renders a radio for false then true, with their labels, its default chosen" do
    html =
      render_row(
        name: "Details in photos",
        type: :boolean,
        default: false,
        widget: :radios,
        labels: %{false: "Remove all details", true: "Keep the camera and the date"}
      )

    assert [false_at, true_at] =
             Regex.scan(~r/<input[^>]*type="radio"[^>]*value="(false|true)"/, html,
               return: :index
             )
             |> Enum.map(fn [{at, _} | _] -> at end)

    assert false_at < true_at
    assert html =~ ~r/<input[^>]*type="radio"[^>]*value="false"[^>]*checked/
    assert html =~ "Remove all details"
    assert html =~ "Keep the camera and the date"
    refute html =~ ~s(class="toggle)
  end

  test "control: a boolean row with no `widget:` renders a toggle" do
    html = render_row(name: "Details in photos", type: :boolean, default: false)

    refute html =~ ~s(type="radio")
  end

  test "control: an enum row with short option labels renders a select" do
    html =
      render_row(
        name: "Sort",
        type: {:enum, [:a, :b]},
        default: :a,
        labels: %{a: "New", b: "Old"}
      )

    assert html =~ "<select"
    refute html =~ ~s(type="radio")
  end

  test "an enum row declared `widget: :radios` renders radios, even with short labels" do
    html =
      render_row(
        name: "Sort",
        type: {:enum, [:a, :b]},
        default: :a,
        labels: %{a: "New", b: "Old"},
        widget: :radios
      )

    assert length(Regex.scan(~r/<input[^>]*type="radio"/, html)) == 2
    refute html =~ "<select"
  end

  test "an enum row declared `widget: :select` renders a select, even with long labels" do
    html =
      render_row(
        name: "Remote media",
        type: {:enum, [:a, :b]},
        default: :a,
        labels: @long_labels,
        widget: :select
      )

    assert html =~ "<select"
    refute html =~ ~s(type="radio")
  end

  test "a radios row with a `label:` shows it as a badge" do
    html =
      render_row(
        name: "Remote media",
        type: {:enum, [:a, :b]},
        default: :a,
        labels: @long_labels,
        label: "Beta"
      )

    assert html =~ ~r/<div[^>]*class="badge[^"]*"[^>]*>\s*Beta\s*<\/div>/
  end

  test "control: a toggle row with no `label:` shows no badge" do
    html = render_row(name: "Keep camera details", type: :boolean, default: false)

    refute html =~ ~r/class="badge/
  end

  test "control: an integer row renders a number input with no step" do
    html = render_row(name: "Rows per page", type: :integer, default: 5, min: 1)

    assert html =~ ~r/<input[^>]*type="number"[^>]*>/
    refute html =~ "step="
  end

  test "a read-only select row keeps the search anchor" do
    html =
      render_row(
        [name: "Corners", type: {:enum, ~w(sharp soft round)}, labels: %{"soft" => "Soft"}],
        read_only: true
      )

    assert html =~ ~s(id="#{anchor()}")
  end

  test "a read-only number row keeps the search anchor" do
    html = render_row([name: "Rows per page", type: :integer, default: 5], read_only: true)

    assert html =~ ~s(id="#{anchor()}")
  end
end
