defmodule Bonfire.UI.Common.SettingsLookPushScopeTest do
  @moduledoc "A look setting saved from a form restyles the page live only when it changes what the page shows: a value saved at account scope is hidden by the profile's own value at user scope, so it changes nothing on screen."
  use Bonfire.UI.Common.ConnCase, async: false
  @moduletag :ui

  alias Bonfire.Common.Config
  alias Bonfire.Common.Settings

  setup do
    account = fake_account!()
    me = fake_user!(account)

    [own_font, other_font | _] = Config.get([:ui, :font_families])

    %{me: me, account: account, own_font: own_font, other_font: other_font}
  end

  defp set_font_at_account_scope(view, font) do
    render_hook(view, "Bonfire.Common.Settings:set", %{
      "_target" => ["ui", "font_family"],
      "ui" => %{"font_family" => font},
      "scope" => "account"
    })
  end

  test "control: with no font of the profile's own, a font saved at account scope restyles the page",
       %{me: me, account: account, other_font: other_font} do
    {:ok, view, _html} = live(conn(user: me, account: account), "/feed/my")

    set_font_at_account_scope(view, other_font)

    assert_push_event(view, "set_font", %{})
  end

  test "a font saved at account scope does not restyle the page when the profile has its own font",
       %{me: me, account: account, own_font: own_font, other_font: other_font} do
    {:ok, _} = Settings.put([:ui, :font_family], own_font, scope: :user, current_user: me)
    me = Bonfire.Me.Users.get_current(me.id)

    {:ok, view, _html} = live(conn(user: me, account: account), "/feed/my")

    set_font_at_account_scope(view, other_font)

    assert Settings.get([:ui, :font_family], nil,
             current_user: Bonfire.Me.Users.get_current(me.id),
             current_account: account
           ) == own_font,
           "precondition: the profile's own font is still the effective one"

    refute_push_event(view, "set_font", %{})
  end
end
