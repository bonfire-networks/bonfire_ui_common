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
