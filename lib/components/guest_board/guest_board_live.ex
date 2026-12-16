defmodule Bonfire.UI.Common.GuestBoardLive do
  @moduledoc """
  The public "board" shell for the pages people see outside the app: the guest Home, About, People directory, Code of conduct, Privacy and Impressum, and the auth pages (log in, sign up, password and email forms).

  """
  use Bonfire.UI.Common.Web, :stateless_component

  Settings.declare_settings_category(:identity,
    name: l("Identity"),
    description:
      l(
        "The instance's name, images and welcome text, how the guest Home looks, and the sign-in pages"
      ),
    parent: :look,
    order: 1
  )

  # Identity's groups: child categories, so each shows as a headed section of the page; the sign-in group is declared with its keys, in `Bonfire.UI.Me.AuthLayoutLive`
  Settings.declare_settings_category(:identity_name,
    name: l("Name & welcome"),
    parent: :identity,
    order: 1
  )

  Settings.declare_settings_category(:identity_images,
    name: l("Images"),
    parent: :identity,
    order: 2
  )

  Settings.declare_settings_category(:identity_visitors,
    name: l("Visitors' pages"),
    description: l("The guest Home and About, before anyone signs in."),
    parent: :identity,
    order: 3
  )

  Settings.declare_settings_category(:identity_announcement,
    name: l("Announcement"),
    parent: :identity,
    order: 4
  )

  @doc "The page shown, for the nav state and to leave out its own masthead action."
  prop page, :atom, default: :home

  @doc "Whether to show the ☰ menu (the board's pages and the instance's links) and the instance's links inline in the header; off on the sign-in pages."
  prop nav, :boolean, default: true

  @doc "Whether to show the masthead's log in / sign up actions."
  prop actions, :boolean, default: true

  @doc "`:page` (720px) or `:form` (580px)."
  prop size, :atom, default: :page, values: [:page, :form]

  @doc "The page lays out its own sheet instead of the default one."
  prop bare, :boolean, default: false

  @doc "DOM id of the default sheet."
  prop sheet_id, :string, default: "guest-board-sheet"

  @doc "Id of the heading that names the default sheet."
  prop labelledby, :string, default: nil

  slot default, required: true

  # what the template reads several times, read once per render
  def render(assigns) do
    layout = header_layout()
    links = if assigns.nav, do: header_links(assigns[:__context__]), else: []

    assigns
    |> assign(
      layout: layout,
      links: links,
      inline_links?: layout != "minimal" and links != [],
      announcement: if(assigns.page == :home, do: announcement()),
      banner: banner_image(),
      icon:
        if(layout != "masthead",
          do:
            Config.declare_and_get(
              [
                category: :identity_images,
                order: 1,
                name: l("Icon"),
                description: l("A small square image for the instance, shown by its name."),
                scopes: [:instance],
                # instance moderators hold `:edit` and get the upload on the configuration page
                access: [edit: {:any, [:configure, :edit]}],
                type: :image,
                upload: {:icon, Bonfire.Files.InstanceIconUploader}
              ],
              [:ui, :theme, :instance_icon],
              nil
            )
        )
    )
    |> render_sface()
  end

  @doc """
  The layout assigns for a view inside the board. For guests the board owns the chrome, so the app sidebars, widgets, page header and mobile dock are off; its header carries the sign in / sign up actions.

      iex> Bonfire.UI.Common.GuestBoardLive.layout_assigns(false)
      [without_sidebar: false, without_secondary_widgets: false, no_header: false, hide_mobile_dock: false]
  """
  def layout_assigns(guest?) do
    [
      without_sidebar: guest?,
      without_secondary_widgets: guest?,
      no_header: guest?,
      hide_mobile_dock: guest?
    ]
  end

  @doc "The configured instance name, falling back to the app name (same fallback as `LogoLive`)."
  def instance_name do
    Config.declare_and_get(
      [
        category: :identity_name,
        order: 1,
        name: l("Name"),
        description: l("The instance's name, shown to visitors and to other instances."),
        scopes: [:instance],
        # instance moderators hold `:edit` and get this field on the configuration page
        access: [edit: {:any, [:configure, :edit]}],
        type: :string
      ],
      [:ui, :theme, :instance_name],
      nil
    ) || Config.app_module().name_and_flavour()
  end

  @doc "The corners the instance picked for the pages visitors see (`sharp`, `soft` or `round`), if any; `soft` is the theme's own (see `#guest-board[data-corners]` in app.css)."
  def corners do
    # as text: see `header_layout/0`
    case Config.declare_and_get(
           [
             category: :identity_visitors,
             order: 2,
             name: l("Corners"),
             description: l("How rounded the corners of the pages visitors see are."),
             scopes: [:instance],
             type: {:enum, ~w(sharp soft round)},
             labels: %{"sharp" => l("Sharp"), "soft" => l("Soft"), "round" => l("Round")}
           ],
           [:ui, :theme, :guest_corners],
           nil
         ) do
      nil -> nil
      corners -> to_string(corners)
    end
  end

  @doc "The instance's announcement for visitors, if it set one and left it switched on."
  def announcement do
    text =
      announcement_on?() &&
        Config.declare_and_get(
          [
            category: :identity_announcement,
            order: 2,
            name: l("Announcement"),
            description: l("A line shown to visitors above the guest Home."),
            scopes: [:instance],
            type: :text
          ],
          [:ui, :theme, :guest_announcement],
          nil
        )

    if is_binary(text) and not Bonfire.Common.Text.blank?(text), do: text
  end

  @doc "Whether the announcement is switched on (`[:ui, :theme, :guest_announcement_on]`); on unless switched off, so a line set before the switch existed still shows."
  def announcement_on?,
    do:
      Types.maybe_to_boolean(
        Config.declare_and_get(
          [
            category: :identity_announcement,
            order: 1,
            name: l("Show the announcement"),
            scopes: [:instance],
            type: :boolean
          ],
          [:ui, :theme, :guest_announcement_on],
          true
        )
      ) != false

  @doc "The configured instance banner image, if any."
  def banner_image,
    do:
      Config.declare_and_get(
        [
          category: :identity_images,
          order: 2,
          name: l("Banner"),
          description: l("A wide image at the top of the pages visitors see."),
          scopes: [:instance],
          # instance moderators hold `:edit` and get the upload on the configuration page
          access: [edit: {:any, [:configure, :edit]}],
          type: :image,
          upload: :banner
        ],
        [:ui, :theme, :instance_image],
        nil
      )

  @doc "Whether guests may browse the people directory (same check as `GuestHeaderLive`)."
  def show_people?(context) do
    not is_nil(current_user_id(context)) or
      Config.get([Bonfire.UI.Me.UsersDirectoryLive, :show_to]) == :guests
  end

  @doc """
  Where one of the instance's links opens: a web address in a new tab (`LinkLive` adds `rel="noopener"`), a page of this instance (a path) in place.

      iex> Bonfire.UI.Common.GuestBoardLive.link_target("https://example.org")
      "_blank"

      iex> Bonfire.UI.Common.GuestBoardLive.link_target("/about")
      nil
  """
  def link_target("/" <> _), do: nil
  def link_target(_), do: "_blank"

  @doc """
  The header's layout, as the instance picked it in the site design Studio (`[:ui, :theme, :guest_header]`): `"logo_left"`, `"masthead"`, or `"minimal"` (the default: name, actions and the ☰ menu).
  """
  def header_layout do
    # as text: the key is declared as a text enum, so a save stores the text, but a value set in config, or saved before the declaration (when `Settings.set/2` turned values into existing atoms), can be an atom
    case to_string(
           Config.declare_and_get(
             [
               category: :identity_visitors,
               order: 1,
               name: l("Header layout"),
               description: l("How the header of the pages visitors see is laid out."),
               scopes: [:instance],
               type: {:enum, ~w(minimal logo_left masthead)},
               labels: %{
                 "minimal" => l("Minimal"),
                 "logo_left" => l("Logo left"),
                 "masthead" => l("Masthead")
               }
             ],
             [:ui, :theme, :guest_header],
             nil
           )
         ) do
      layout when layout in ["logo_left", "masthead"] -> layout
      _ -> "minimal"
    end
  end

  @doc "How many links the instance can put in its header, as the links editors allow (the site design Studio's Header tab and the instance's About tab): the `max:` that `community_links/0` declares, which every save of the links is checked against."
  def max_header_links,
    # the registry is built from a scan of modules on first use: 6 if it holds no declaration for the key
    do:
      Bonfire.Common.ConfigSettingsRegistry.declaration(
        Config.keys_tree([:ui, :theme, :instance_welcome, :links])
      )[:max] ||
        6

  @doc "The instance's links for the header (its community links): only safe addresses (`Bonfire.Common.URIs.safe_link?/1`, since links stored before that check, or set in config, never went through it), and no link to the people directory when visitors can't see it, as `nav_items/1` does."
  def header_links(context) do
    show_people? = show_people?(context)

    Enum.filter(community_links(), fn {_name, url} ->
      Bonfire.Common.URIs.safe_link?(url) and
        (url != "/users" or show_people?)
    end)
  end

  @doc "The instance's configured community links, as `{name, url}` tuples."
  def community_links do
    Config.declare_and_get(
      [
        category: :identity_visitors,
        order: 3,
        name: l("Header links"),
        description: l("The instance's own links, in the header of the pages visitors see."),
        scopes: [:instance],
        type: {:list, :link},
        max: 6
      ],
      [:ui, :theme, :instance_welcome, :links],
      []
    )
    |> Bonfire.UI.Common.WidgetCommunityLinksLive.localised_links()
  end

  @doc """
  Link opts marking the current page for assistive tech and styling.

      iex> Bonfire.UI.Common.GuestBoardLive.current_opts(:about, :about)
      ["aria-current": "page"]

      iex> Bonfire.UI.Common.GuestBoardLive.current_opts(:home, :about)
      []
  """
  def current_opts(page, page), do: ["aria-current": "page"]
  def current_opts(_, _), do: []

  @doc """
  The sheet's width classes: `:page` (720px) or `:form` (580px), with side padding only until it fits. The header is wider (`max-w-260`, 1040px).

      iex> Bonfire.UI.Common.GuestBoardLive.sheet_width(:form)
      "max-w-145 sm:px-0"
  """
  def sheet_width(:form), do: "max-w-145 sm:px-0"
  def sheet_width(_page), do: "max-w-180 md:px-0"

  @doc "The board's navigation entries as `{page, path, label}`, respecting directory visibility."
  def nav_items(context) do
    [
      {:home, "/", l("Explore")},
      {:about, "/about", l("About")},
      show_people?(context) && {:people, "/users", l("People")},
      {:conduct, "/conduct", l("Code of conduct")},
      {:privacy, "/privacy", l("Privacy")}
    ]
    |> Enum.filter(& &1)
  end

  @doc "The instance's own pages linked in the footer, as `{path, label}`."
  def footer_pages do
    [
      {"/about", l("About")},
      {"/conduct", l("Code of conduct")},
      {"/privacy", l("Privacy")},
      Config.get([:terms, :impressum]) not in [nil, ""] && {"/impressum", l("Impressum")}
    ]
    |> Enum.filter(& &1)
  end
end
