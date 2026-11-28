defmodule Bonfire.UI.Common.GuestAuthActionsLive do
  @moduledoc """
  The guest Sign in / Sign up links, shared by the mobile dock, the nav sidebar and the guest board header so all offer the same actions. On invite-only instances Sign up becomes the instance's way in (`Bonfire.UI.Me.InviteRequestLive.action/0`), if it has one. Renders bare links; the caller owns the layout.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  prop login_class, :css_class, default: "btn btn-soft"
  prop signup_class, :css_class, default: "btn btn-primary"
  prop login_id, :string, default: nil
  prop signup_id, :string, default: nil

  @doc "The page shown, whose own action is left out."
  prop current, :atom, default: nil
end
