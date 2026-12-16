defmodule Bonfire.UI.Common.VocabularySettingsLive do
  @moduledoc """
  For each kind of block whose wording can be chosen (see `Bonfire.Common.Vocabulary`), a select of the presets and "Custom…". Choosing "Custom…" shows a field for each phrase of the block, to word it in one's own words. Rendered as the row of the `[Bonfire.Common.Vocabulary]` declaration on the Appearance page, for the scope being edited, so the same form serves the user and the instance's admin.
  """
  use Bonfire.UI.Common.Web, :stateless_component
  alias Bonfire.Common.Vocabulary

  # declared here rather than where the presets are read (`Vocabulary.preset_id/2`), as one row for every kind: the key is built per kind at runtime, and bonfire_common can't name this editor
  Bonfire.Common.Settings.declare_key([Bonfire.Common.Vocabulary],
    category: :appearance_wording,
    order: 1,
    name: l("Wording"),
    description: l("How some blocks are worded, from a preset or in your own words."),
    scopes: [:user, :instance],
    # typed so that typed-in phrases stay texts ("true", "2026"): without a type they would be converted as an undeclared key's are
    type: :map,
    component: __MODULE__
  )

  prop scope, :any, default: nil

  @doc "The settings the scope being edited reads from (see `Bonfire.Common.Settings.LiveHandler.scoped/2`), to tell whether it has chosen \"Custom…\". Worked out from `scope` when not given (as on a page generated from declarations)."
  prop scoped, :any, default: nil

  def render(assigns) do
    assigns
    |> assign(
      :scoped,
      assigns.scoped ||
        Bonfire.Common.Settings.LiveHandler.scoped(assigns.scope, assigns[:__context__])
    )
    |> render_sface()
  end

  @doc "Whether the scope chose to word a kind in its own words, which is when its fields are shown."
  def custom?(kind, scoped), do: Vocabulary.preset_id(kind, context: scoped) == :custom

  @doc "What the field of a phrase is called. A phrase this does not know is named by its key."
  def phrase_label(:title), do: l("Title")
  def phrase_label(:empty), do: l("Message when there is nothing to show")
  def phrase_label(:view_all), do: l("Label of the \"View all\" link")
  def phrase_label(key), do: key |> to_string() |> String.replace("_", " ") |> String.capitalize()

  @doc "The wording a blank field falls back to, shown in it so it is clear what typing replaces."
  def default_text(kind, key), do: Vocabulary.phrase(Vocabulary.default_preset(kind), key) || ""
end
