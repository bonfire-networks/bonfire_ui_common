defmodule Bonfire.UI.Common.NavSidebarLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop sidebar_widgets, :list, default: []
  prop page, :any, default: nil
  prop selected_tab, :any, default: nil
  prop nav_items, :list, default: []
  prop nav_layout, :string, default: "classic"

  @doc """
  Returns true if the current nav item is active.

  Matches against the `page` assign first (set explicitly by each view, e.g.
  `"about"`, `"conduct"`, `"groups"`, `"users"`, `"home"`) and falls back to the
  current URL path (needed for `/feed`, which sets no `page`).
  """
  def nav_active?(context, page, opts \\ []) do
    pages = List.wrap(opts[:pages])
    paths = List.wrap(opts[:paths])

    (is_binary(page) and page in pages) or path_active?(context, paths)
  end

  defp path_active?(_context, []), do: false

  defp path_active?(context, paths) do
    current =
      case current_url(context) do
        url when is_binary(url) -> URI.parse(url).path || url
        _ -> nil
      end

    is_binary(current) and
      Enum.any?(paths, fn p -> current == p or String.starts_with?(current, p <> "/") end)
  end

  @doc "The heading above the guest log in / sign up actions: the instance's tagline, or \"Welcome to <app name>\" when it has none, as `Bonfire.UI.Me.AboutIntroLive` shows on the guest Home."
  def tagline do
    case Config.declare_and_get(
           [
             category: :identity_name,
             order: 2,
             name: l("Headline"),
             description: l("A short line about the instance, shown to visitors under its name."),
             scopes: [:instance],
             # instance moderators hold `:edit` and get this field on the configuration page
             access: [edit: {:any, [:configure, :edit]}],
             type: :string
           ],
           [:ui, :theme, :instance_tagline],
           nil
         ) do
      tagline when is_binary(tagline) and tagline != "" -> tagline
      _ -> l("Welcome to %{name}", name: Config.app_module().name_and_flavour())
    end
  end
end
