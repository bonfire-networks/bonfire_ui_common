defmodule Bonfire.UI.Common.ObjectIcon do
  @moduledoc """
  The icon that stands for an object (`name/2`), and the shape of an icon as an SVG (`svg/1`) for where the stylesheet doesn't reach, such as inside an image.
  """
  use Bonfire.Common.Utils
  alias Bonfire.Classify.Category
  alias Bonfire.Common.Types
  alias Bonfire.Common.URIs
  alias Bonfire.Data.Identity.User
  alias Bonfire.Data.Social.Post
  alias Bonfire.UI.Common.NavTileLive
  alias Bonfire.UI.Common.SmartInputModule

  @person "ph:user-fill"
  @group "ph:users-three-fill"
  @topic "ph:hash-fill"
  @comment "ph:chat-circle-fill"
  @invite "ph:user-plus-fill"

  # adds each icon to the stylesheet, as a literal `<#Icon>` would
  for icon <- [@person, @group, @topic, @comment, @invite],
      do: Iconify.prepare(icon, :css)

  @doc """
  The name of the icon for an object, or for an `:invite`. nil for a type that has none, and for an organisation.

  A group or topic has the one it picked, if any. An event, an article, a post and so on have the one that their composer declares (`c:Bonfire.UI.Common.SmartInputModule.smart_input_icon/1`).

  It only reads what is loaded and makes no queries, so a group without its settings has the icon of any group, and a user without `:shared_user` that of a person.

  Options:
  - `object_type`: when the caller knows it already
  - `reply?`: whether a post is a reply, which has an icon of its own
  """
  def name(object, opts \\ [])
  def name(:invite, _opts), do: @invite

  def name(object, opts) do
    case opts[:object_type] || Types.object_type(object) do
      User ->
        if !URIs.shared_user?(object, preload_if_needed: false), do: @person

      :group ->
        NavTileLive.picked_icon(object) || @group

      Category ->
        NavTileLive.picked_icon(object) || category_icon(object)

      Post ->
        if opts[:reply?], do: @comment, else: composer_icon(Post)

      type ->
        composer_icon(type)
    end
  end

  # a caller may give the schema as the type, for a group too
  defp category_icon(%{type: :group}), do: @group
  defp category_icon(_), do: @topic

  defp composer_icon(type) do
    case SmartInputModule.smart_input_modules_types() do
      %{^type => module} when is_atom(module) and not is_nil(type) ->
        maybe_apply(module, :smart_input_icon, [type], fallback_return: nil)

      _ ->
        nil
    end
  end

  @doc "The SVG of an icon by its name, in `currentColor`, or nil if it isn't in the compiled set. It reads the stylesheet each time, so it is for an image that is made now and then, not for a page."
  def svg(icon) when is_binary(icon) and icon != "" do
    Enum.find_value(stylesheets(), fn path ->
      with {:ok, css} <- File.read(path),
           [_, rule] <- String.split(css, ~s([iconify="#{icon}"]), parts: 2),
           [_, svg] <-
             Regex.run(~r/\A\s*\{\s*--Iy:\s*url\("data:image\/svg\+xml;utf8,([^"]+)"\)/, rule),
           "<svg " <> _ = svg <- URI.decode(svg) do
        svg
      else
        _ -> nil
      end
    end)
  end

  def svg(_), do: nil

  # the one that compiling adds to, then the copy that browsers get, which is the only one in a release
  defp stylesheets do
    [
      Path.join(Iconify.static_path(), "icons.css"),
      Application.app_dir(:bonfire_ui_common, "priv/static/images/icons/icons.css")
    ]
  end
end
