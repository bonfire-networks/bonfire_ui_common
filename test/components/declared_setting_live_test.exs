defmodule Bonfire.UI.Common.DeclaredSettingLiveTest do
  @moduledoc "Every row a declaration generates carries the anchor a settings search result links to (`#` + `DeclaredSettingLive.dom_id/1`, `Bonfire.UI.Me.SettingsSearchLive`), and a control named for screen readers. See `team-docs/plans/settings-bug-batch-2.md` (A7)."
  use Bonfire.UI.Common.ConnCase, async: true
  use Surface.LiveViewTest

  @moduletag :ui

  alias Bonfire.UI.Common.DeclaredSettingLive

  @keys [:bonfire_ui_common, :test_batch_2, :row]

  doctest Bonfire.UI.Common.DeclaredSettingLive, only: [upload: 1, row_widget: 1], import: true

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

  # text rows save with their Save button, not on every keystroke
  test "a string row is a labelled text input in a form that saves on submit" do
    html = render_row(name: "Instance name", type: :string)

    assert html =~ ~r/<input[^>]*type="text"[^>]*id="#{anchor()}"/
    assert html =~ ~r/<label[^>]*for="#{anchor()}"[^>]*>\s*Instance name/
    assert html =~ ~s(phx-submit="Bonfire.Common.Settings:save")
    refute html =~ ~s(phx-change="Bonfire.Common.Settings:set")
  end

  test "a text row is a labelled textarea" do
    html = render_row(name: "Announcement", type: :text)

    assert html =~ ~r/<textarea[^>]*id="#{anchor()}"/
    assert html =~ ~r/<label[^>]*for="#{anchor()}"[^>]*>\s*Announcement/
  end

  test "a read-only string row is disabled and has no Save button" do
    html = render_row([name: "Instance name", type: :string], read_only: true)

    assert html =~ ~r/<input[^>]*id="#{anchor()}"[^>]*disabled/
    assert render_row(name: "Instance name", type: :string) =~ ~r/<button[^>]*type="submit"/
    refute html =~ ~r/<button[^>]*type="submit"/
  end

  # a list adds and removes through the editor's own forms, which can't sit inside the row's
  test "a list of domains is the list editor, outside any row form" do
    html = render_row(name: "Signup domains", type: {:list, :domain})

    assert html =~ ~s(id="#{anchor()}")
    assert html =~ ~r/<div[^>]*data-scope="#{anchor()}"/
    refute html =~ ~r/<form[^>]*data-scope=/
    assert html =~ "Add"
    assert html =~ "copy/paste a list"
  end

  # a list of text may hold commas within an item, so only domains split a paste
  test "a list of text doesn't split what is pasted" do
    html = render_row(name: "Phrases", type: {:list, :string})

    refute html =~ "copy/paste a list"
  end

  # an image without `upload:` stays edited by hand where it is (the sign-in images, shown for one layout)
  test "an image with no upload hint gets no row" do
    refute render_row(name: "Auth page logo", type: :image) =~ "data-scope"
  end

  test "a read-only image row has no upload" do
    html = render_row([name: "Banner", type: :image, upload: :banner], read_only: true)

    assert html =~ ~r/<div[^>]*data-scope="#{anchor()}"/
    # the editable row has it, so its absence here means something
    assert render_row(name: "Banner", type: :image, upload: :banner) =~ "upload_banner"
    refute html =~ "upload_banner"
  end

  # a type with no control shows the value in force, so the setting is seen on its page and a search result can land on it
  test "a map row shows its value, with the search anchor and no form" do
    html = render_row(name: "Remote media", type: :map, default: %{"size" => 640})

    assert html =~ ~r/<div[^>]*data-scope="#{anchor()}"/
    assert html =~ "Remote media"
    assert html =~ "640"
    refute html =~ "<form"
  end

  test "a map row with no value says it isn't set" do
    html = render_row(name: "Remote media", type: :map)

    assert html =~ ~r/<div[^>]*data-scope="#{anchor()}"/
    assert html =~ "Not set"
    # the control: a value is shown in place of it
    refute render_row(name: "Remote media", type: :map, default: %{"size" => 640}) =~ "Not set"
  end

  test "a declaration with no type shows its value" do
    html = render_row(name: "Untyped", default: "plain value")

    assert html =~ ~r/<div[^>]*data-scope="#{anchor()}"/
    assert html =~ "plain value"
  end

  test "a markdown row is a labelled textarea" do
    html = render_row(name: "Welcome text", type: :markdown)

    assert html =~ ~r/<textarea[^>]*id="#{anchor()}"/
    assert html =~ ~r/<label[^>]*for="#{anchor()}"[^>]*>\s*Welcome text/
  end

  # the links editor saves through its own form, which can't sit inside the row's
  test "a list of links is the links editor, outside any row form" do
    html = render_row(name: "Header links", type: {:list, :link}, max: 6)

    assert html =~ ~r/<div[^>]*data-scope="#{anchor()}"/
    refute html =~ ~r/<form[^>]*data-scope=/
    assert html =~ ~s(data-role="add_link")
  end

  # the links editor has no read-only state
  test "a read-only list of links shows the value, with no editor" do
    html =
      render_row(
        [
          name: "Header links",
          type: {:list, :link},
          default: [%{"name" => "Forum", "url" => "/forum"}]
        ],
        read_only: true
      )

    assert html =~ ~r/<div[^>]*data-scope="#{anchor()}"/
    assert html =~ "Forum"
    refute html =~ ~s(data-role="add_link")
  end

  # a declaration's own editor has no read-only state either
  test "a read-only row with an editor of its own shows the value, with no editor" do
    html =
      render_row(
        [
          name: "Theme",
          type: {:enum, [:system, :dark]},
          default: :dark,
          component: Bonfire.UI.Common.ChangeThemesLive
        ],
        read_only: true
      )

    assert html =~ ~r/<div[^>]*data-scope="#{anchor()}"/
    refute html =~ "theme-settings-"
  end

  test "a read-only list row has no add field" do
    html = render_row([name: "Signup domains", type: {:list, :string}], read_only: true)

    assert html =~ ~s(id="#{anchor()}")
    refute html =~ ~s(name="item")
  end
end
