defmodule Bonfire.UI.Common.CustomThemeGroupLiveTest do
  use Bonfire.UI.Common.DataCase, async: true

  import Phoenix.LiveViewTest

  alias Bonfire.UI.Common.CustomThemeGroupLive

  doctest CustomThemeGroupLive, import: true
  doctest Bonfire.UI.Common.ThemeThumbnailLive, import: true

  setup do
    {:ok, user: fake_user!()}
  end

  test "an unset colour is labelled as inherited from its base theme", %{user: user} do
    document = render_group(user, custom_tokens: %{}, base_theme: "jacobin")

    assert Floki.attribute(document, "button", "aria-label") == [
             "Buttons, Inherited",
             "Buttons: text, Inherited"
           ]

    assert Floki.attribute(document, "[data-color=color-primary]", "style") ==
             ["background-color: var(--color-primary)"]

    refute Floki.text(document) =~ "Changed"
  end

  test "a stored colour value replaces the inherited label", %{user: user} do
    document = render_group(user, custom_tokens: %{"color-primary-content" => "#abcdef"})

    assert Floki.attribute(document, "button", "aria-label") == [
             "Buttons, Inherited",
             "Buttons: text, #abcdef"
           ]

    assert Floki.text(document) =~ "Changed"

    assert Floki.attribute(document, "[data-color=color-primary-content]", "style") ==
             ["background-color: var(--color-primary); color: var(--color-primary-content)"]
  end

  # an icon is a `div`, which a browser moves out of a `p`: the contrast hook then finds no number to fill, and its error leaves the page loading
  test "the contrast warnings are not paragraphs", %{user: user} do
    document = render_group(user, [])

    assert [_] = Floki.find(document, "[phx-hook$='#Contrast'] [data-role=contrast]")
    assert Floki.find(document, "p div") == []
  end

  defp render_group(user, overrides) do
    defaults = [
      group: %{
        name: "Buttons",
        description: nil,
        colours: ["primary", "primary-content"],
        contrasts: [{"Hard to read", "primary", "primary-content"}]
      },
      editing: nil,
      target: nil,
      custom_tokens: %{},
      id_prefix: "theme-settings-user",
      scope: "user",
      base_theme: "dark",
      theme_style: "",
      __context__: %{current_user: user}
    ]

    render_component(&CustomThemeGroupLive.render/1, Keyword.merge(defaults, overrides))
    |> Floki.parse_fragment!()
  end
end
