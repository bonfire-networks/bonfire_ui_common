defmodule Bonfire.UI.Common.WidgetWelcomeLive do
  @moduledoc "The instance's header and admin-written welcome text, followed by its facts (At a glance) unless the viewer turned them off."
  use Bonfire.UI.Common.Web, :stateless_component

  alias Bonfire.Common.Config

  declare_widget(l("Welcome"),
    id: :welcome,
    skeleton: :text,
    # each member chooses in edit mode whether the facts show
    settings: Bonfire.UI.Common.WidgetWelcomeFactsLive,
    description: l("A greeting with your space's name")
  )

  @doc "Whether the viewer shows the instance's facts under the welcome text; on by default."
  def show_facts?(context),
    do: Bonfire.Common.Settings.get([__MODULE__, :show_facts], true, context) != false

  @doc "The instance's name and member count, cached for a minute (also the guest Home's people line, `Bonfire.UI.Me.WidgetIntroLive`). Pass `cache: :reset` to bust it."
  def community(opts \\ []),
    do:
      Bonfire.Common.Cache.maybe_apply_cached(
        &load_community/0,
        [],
        opts
        |> Keyword.put_new(:expire, 60_000)
        # a failed count shows the instance without one, instead of taking the page down
        |> Keyword.put(:guard, true)
        |> Keyword.put(:fallback, %{
          name: Bonfire.UI.Common.GuestBoardLive.instance_name(),
          members: nil
        })
      )

  @doc false
  def load_community do
    %{
      name: Bonfire.UI.Common.GuestBoardLive.instance_name(),
      # `nil` when the admin hides the member count, as nodeinfo and the Mastodon API do; people who can sign in, so not the instance's federation bot
      members: maybe_apply(Bonfire.Me.Users, :maybe_count, [:with_account], fallback_return: nil)
    }
  end

  @doc "The welcome title and text, or `nil` when the instance has written no text."
  def welcome do
    case Config.declare_and_get(
           [
             category: :identity_name,
             order: 5,
             name: l("Welcome text"),
             description: l("What visitors read about the instance on the guest Home and About."),
             scopes: [:instance],
             type: :markdown
           ],
           [:ui, :theme, :instance_welcome, :description],
           nil
         ) do
      text when is_binary(text) and text != "" ->
        %{title: welcome_title(), text: text}

      _ ->
        nil
    end
  end

  defp welcome_title,
    do:
      Config.declare_and_get(
        [
          category: :identity_name,
          order: 4,
          name: l("Welcome title"),
          description: l("The heading above the welcome text."),
          scopes: [:instance],
          type: :string
        ],
        [:ui, :theme, :instance_welcome, :title],
        nil
      )
end
