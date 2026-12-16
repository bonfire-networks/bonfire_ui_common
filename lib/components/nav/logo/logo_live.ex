defmodule Bonfire.UI.Common.LogoLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop with_name, :boolean, default: false

  prop image_class, :css_class, default: nil

  prop name_class, :css_class, default: nil

  @doc "The instance banner to show in place of the icon, or nil when that setting is off or no banner is set"
  def banner_as_icon do
    # a "false" stored as text before the declaration must not count as on
    if Types.maybe_to_boolean(
         Config.declare_and_get(
           [
             category: :identity_images,
             order: 3,
             name: l("Use the banner instead of the icon"),
             description:
               l("Show the instance banner in the top left corner, in place of the icon."),
             scopes: [:instance],
             access: [read: :edit],
             type: :boolean
           ],
           [:ui, :theme, :banner_as_icon],
           false
         )
       ) == true,
       do: Bonfire.UI.Common.GuestBoardLive.banner_image()
  end
end
