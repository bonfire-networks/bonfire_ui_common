defmodule Bonfire.UI.Common.ChangeThemesLive do
  @moduledoc """
  The theme picker: a drawing of the app in each theme mode, and the editor of the custom colours and corners.

  Stateful only to know which colour is being edited (`edit_colour`). Saving stays with `Bonfire.Common.Settings.LiveHandler`, whose events the buttons send to the page.
  """
  use Bonfire.UI.Common.Web, :stateful_component

  alias Bonfire.Common.Settings.LiveHandler
  alias Bonfire.UI.Common.ThemeHelper

  prop scope, :any, default: nil

  data editing, :string, default: nil

  def update(assigns, socket) do
    socket = assign(socket, assigns)
    scope = socket.assigns[:scope]
    context = socket.assigns[:__context__]
    scoped = LiveHandler.scoped(scope, context)
    instance_scope? = scope in [:instance, "instance"]

    # The scope's own overrides are read once and reused by every control. User/account
    # and instance overrides are stored under distinct keys and never mix.
    custom_tokens = custom_tokens(scope, scoped)

    # the mode chosen in THIS scope only: :instance_default means no choice of its
    # own, so the instance's settings cascade through (the default for new users)
    selected =
      if instance_scope?,
        do: preferred(scoped),
        else: ThemeHelper.own_theme_preference(scoped) || :instance_default

    {:ok,
     socket
     |> assign(ThemeHelper.theme_names(scoped))
     |> assign(
       id_prefix: "theme-settings-#{scope_id(scope)}",
       instance_scope: instance_scope?,
       # the instance-scope picker sets the default itself, so it can't also follow it
       instance: if(!instance_scope?, do: instance_theme(context)),
       selected: selected,
       custom_tokens: custom_tokens,
       # The configured dark theme is the base for custom themes. Only stored overrides
       # are emitted here, exactly as ThemeHelper applies them to the page.
       theme_style: DaisyTheme.style_attr_overrides(custom_tokens),
       preview_style:
         radius_groups()
         |> Map.new(&{&1.token, "inherit"})
         |> Map.merge(custom_tokens)
         |> DaisyTheme.style_attr_overrides(),
       themes_dark: Settings.get([:ui, :themes_dark], ["dark"], scoped) |> List.wrap(),
       themes_light: Settings.get([:ui, :themes_light], ["light"], scoped) |> List.wrap()
     )}
  end

  # the colour that is already open closes, and so does no colour
  def handle_event("edit_colour", params, socket) do
    colour = params["colour"]

    {:noreply,
     assign(socket,
       editing: if(colour != socket.assigns.editing and colour in colours(), do: colour)
     )}
  end

  defp instance_theme(context) do
    scoped = LiveHandler.scoped(:instance, context)

    ThemeHelper.theme_names(scoped)
    |> Map.merge(%{
      mode: preferred(scoped),
      style: custom_tokens(:instance, scoped) |> DaisyTheme.style_attr_overrides()
    })
  end

  defp preferred(scoped),
    do:
      Settings.get([:ui, :theme, :preferred], :system, scoped)
      |> ThemeHelper.normalize_preference()

  defp custom_tokens(scope, scoped) do
    Settings.get([:ui, :theme, ThemeHelper.custom_theme_key(scope)], %{}, scoped)
    |> Bonfire.Common.Enums.stringify_keys()
  end

  defp scope_id(nil), do: "user"
  defp scope_id(scope) when is_atom(scope), do: scope |> Atom.to_string() |> scope_id()

  defp scope_id(scope) when is_binary(scope) do
    String.replace(scope, ~r/[^a-zA-Z0-9_-]/, "-")
  end

  defp scope_id(_), do: "scoped"

  defp modes,
    do: [system: l("Automatic"), light: l("Light"), dark: l("Dark"), custom: l("Custom")]

  defp mode_name(mode), do: modes()[mode] || l("Dark")

  # the colours most of a page is made of: each group is a fill with the text on it, and what to check the contrast of
  defp main_colour_groups do
    [
      %{
        name: l("Page"),
        description: l("Background and text"),
        colours: ["base-100", "base-content"],
        contrasts: [{l("Text hard to read"), "base-100", "base-content"}]
      },
      %{
        name: l("Buttons and links"),
        description: l("Fill and its text"),
        colours: ["primary", "primary-content"],
        contrasts: [
          {l("Text hard to read"), "primary", "primary-content"},
          {l("Links hard to read"), "base-100", "primary"}
        ]
      },
      %{
        name: l("Cards"),
        description: l("Quotes, menus, panels"),
        colours: ["base-200"],
        contrasts: [{l("Text hard to read"), "base-200", "base-content"}]
      }
    ]
  end

  defp more_colour_groups do
    [
      %{
        name: l("Wells"),
        description: l("Recessed areas"),
        colours: ["base-300"],
        contrasts: [{l("Text hard to read"), "base-300", "base-content"}]
      }
      | for {colour, name} <- [
              {"secondary", l("Secondary")},
              {"accent", l("Accent")},
              {"neutral", l("Neutral")},
              {"info", l("Info")},
              {"success", l("Success")},
              {"warning", l("Warning")},
              {"error", l("Error")}
            ] do
          %{
            name: name,
            description: nil,
            colours: [colour, "#{colour}-content"],
            contrasts: [{l("Text hard to read"), colour, "#{colour}-content"}]
          }
        end
    ]
  end

  defp colours, do: Enum.flat_map(main_colour_groups() ++ more_colour_groups(), & &1.colours)

  defp radius_groups do
    [
      %{token: "radius-box", label: l("Card corners"), description: l("Cards, menus, dialogs")},
      %{
        token: "radius-field",
        label: l("Field corners"),
        description: l("Text fields, selects, tabs")
      },
      %{
        token: "radius-selector",
        label: l("Badge corners"),
        description: l("Checkboxes, switches, badges")
      }
    ]
  end

  defp radius_selected?(custom_tokens, token, nil), do: !Map.has_key?(custom_tokens, token)

  defp radius_selected?(custom_tokens, token, radius),
    do: Map.get(custom_tokens, token) == radius
end
