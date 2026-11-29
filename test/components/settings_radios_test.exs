defmodule Bonfire.UI.Common.SettingsRadiosLiveTest do
  @moduledoc """
  `Bonfire.UI.Common.SettingsRadiosLive`: the `:segmented` variant (Customize's card) show what is in effect and say when it is inherited rather than chosen; the default `:list` variant stays as it was.
  """
  use Bonfire.UI.Common.ConnCase, async: true

  use Bonfire.Common.Settings

  @keys [:test_settings_radios, :choice]
  @options [{"first", "First"}, {"second", "Second"}, {"third", "Third"}]

  setup do
    account = fake_account!()
    {:ok, account: account, user: fake_user!(account)}
  end

  defp render_radios(user, account, opts) do
    render_component(
      &Bonfire.UI.Common.SettingsRadiosLive.render/1,
      Map.merge(
        %{
          keys: @keys,
          options: @options,
          name: "Choice",
          __context__: %{
            current_user: Bonfire.Me.Users.get_current(user.id),
            current_account: account
          }
        },
        Map.new(opts)
      )
    )
    |> Floki.parse_document!()
  end

  defp checked(doc), do: Floki.attribute(doc, "input[type=radio][checked]", "value")
  defp inherited?(doc), do: Floki.find(doc, "[data-role=inherited_setting]") != []

  test "segmented: with nothing of its own, the inherited value shows as chosen and is marked as inherited",
       %{user: user, account: account} do
    {:ok, _} = Settings.put(@keys, "second", current_account: account, scope: :account)

    doc = render_radios(user, account, variant: :segmented)

    assert checked(doc) == ["second"]
    assert inherited?(doc)
  end

  test "segmented: its own choice shows as chosen, with no inherited marker", %{
    user: user,
    account: account
  } do
    {:ok, _} = Settings.put(@keys, "second", current_account: account, scope: :account)
    Settings.put(@keys, "third", current_user: user)

    doc = render_radios(user, account, variant: :segmented)

    assert checked(doc) == ["third"]
    refute inherited?(doc)
  end

  test "list (the default) is unchanged: no header, no marker, and an inherited value isn't checked",
       %{user: user, account: account} do
    {:ok, _} = Settings.put(@keys, "second", current_account: account, scope: :account)

    doc = render_radios(user, account, variant: :list)

    assert checked(doc) == []
    refute inherited?(doc)
    refute Floki.text(doc) =~ "Choice"
  end
end
