defmodule Bonfire.UI.Common.MaskedSecretInputLiveTest do
  @moduledoc "The masked secret field shows whether a value is set and where it comes from, and never the value."
  use Bonfire.UI.Common.ConnCase, async: true
  use Surface.LiveViewTest

  @moduletag :ui

  alias Bonfire.UI.Common.MaskedSecretInputLive

  defp render_field(props) do
    assigns = %{props: Map.new(props)}

    render_surface do
      ~F"""
      <MaskedSecretInputLive name="mail[key]" {...@props} />
      """
    end
  end

  test "never renders a value, whatever is passed" do
    html =
      render_field(
        set?: true,
        value: "sk_live_TOPSECRET",
        current_value: "sk_live_TOPSECRET"
      )

    refute html =~ "value="
    refute html =~ "TOPSECRET"
  end

  test "is a password input with autocomplete and spellcheck off" do
    html = render_field(set?: false)
    assert html =~ ~s(type="password")
    assert html =~ ~s(name="mail[key]")
    assert html =~ ~s(autocomplete="new-password")
    assert html =~ ~s(spellcheck="false")
  end

  test "status text compares the source with the page's own scope" do
    assert render_field(set?: false) =~ "Not set"
    set = render_field(set?: true)
    assert set =~ ~r/>\s*Set\s*</
    refute set =~ "Not set"

    # a lower layer than the page's own
    assert render_field(set?: true, scope: :user, source: {:default_from_env, "MAIL_KEY"}) =~
             "Set by the server (MAIL_KEY)"

    assert render_field(set?: true, scope: :instance, source: {:default_from_env, "MAIL_KEY"}) =~
             "Set by the server (MAIL_KEY)"

    assert render_field(set?: true, scope: :user, source: :instance) =~ "Set by the instance"

    # the page's own layer: plain "Set"
    refute render_field(set?: true, scope: :user, source: :user) =~ "Set by"
    refute render_field(set?: true, scope: :instance, source: :instance) =~ "Set by"
    assert render_field(set?: true, scope: :instance, source: :instance) =~ ~r/>\s*Set\s*</
  end

  test "override hint only for a layer below the page's own" do
    assert render_field(set?: true, scope: :instance, source: {:default_from_env, "MAIL_KEY"}) =~
             "masked_secret_override_hint"

    assert render_field(set?: true, scope: :user, source: :instance) =~
             "masked_secret_override_hint"

    refute render_field(set?: true, scope: :user, source: :user) =~ "masked_secret_override_hint"

    refute render_field(set?: true, scope: :instance, source: :instance) =~
             "masked_secret_override_hint"

    refute render_field(set?: true) =~ "masked_secret_override_hint"
  end

  test "the source a Secret from Settings carries ({:default_from_env, var}) reads as the server's" do
    source =
      Bonfire.Common.Secret.source(
        Bonfire.Common.Secret.new("x", {:default_from_env, "MAIL_KEY"})
      )

    html = render_field(set?: true, scope: :instance, source: source)
    assert html =~ "Set by the server (MAIL_KEY)"
    assert html =~ "masked_secret_override_hint"
  end

  test "keep-current hint only when set" do
    assert render_field(set?: true) =~ "masked_secret_keep_hint"
    refute render_field(set?: false) =~ "masked_secret_keep_hint"
  end

  test "remove button only when set and an event is given" do
    html = render_field(set?: true, remove_event: "Bonfire.Common.Settings:delete")
    assert html =~ "masked_secret_remove"
    assert html =~ ~s(phx-click="Bonfire.Common.Settings:delete")
    refute render_field(set?: false, remove_event: "x") =~ "masked_secret_remove"
    refute render_field(set?: true) =~ "masked_secret_remove"
  end

  test "id is derived from name unless given" do
    assert render_field([]) =~ ~s(id="secret_mail_key_")
    assert render_field(id: "mine") =~ ~s(id="mine")
  end
end
