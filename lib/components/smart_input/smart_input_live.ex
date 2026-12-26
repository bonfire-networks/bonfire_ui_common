defmodule Bonfire.UI.Common.SmartInputLive do
  use Bonfire.UI.Common.Web, :stateless_component
  alias Bonfire.UI.Common.SmartInput.LiveHandler

  @not_chosen "not_chosen"

  # prop user_image, :string, required: true
  # prop create_object_type, :any, default: nil
  prop reply_to_id, :any, default: nil

  @doc "The loaded boundary of what's replied to (`Bonfire.Boundaries.boundaries_on_objects/2`), so its preview here shows it only if the viewer may read it"
  prop reply_to_boundary, :any, default: nil
  prop context_id, :string, default: nil, required: false
  prop composer_dom_id, :any, default: nil
  prop smart_input_component, :atom, default: nil
  prop to_boundaries, :any, default: nil
  prop boundary_preset, :any, default: nil
  prop to_circles, :list, default: []
  prop exclude_circles, :list, default: []
  prop verb_permissions, :map, default: %{}
  prop mentions, :list, default: []
  prop context_group, :any, default: nil
  prop event_target, :any, default: nil
  prop open_boundaries, :boolean, default: false
  prop smart_input_opts, :map, default: %{}
  prop showing_within, :atom, default: nil
  prop activity, :any, default: nil
  prop object, :any, default: nil
  prop activity_inception, :any, default: nil
  prop quoted_object, :any, default: nil
  prop quoted_boundary, :any, default: nil
  prop quoted_url, :string, default: nil
  # prop title_open, :boolean, default: nil
  prop title_prompt, :string, default: nil
  prop preloaded_recipients, :list, default: nil

  prop page, :any, default: nil
  prop selected_cover, :any, default: nil
  prop boundaries_modal_id, :string, default: :sidebar_composer
  prop reset_smart_input, :boolean, default: false

  prop uploads, :any, default: nil
  prop uploaded_files, :any, default: nil
  prop trigger_submit, :boolean, default: nil
  # Classes to customize the smart input appearance
  prop replied_activity_class, :css_class, default: "flex-1 reply_to_in_composer overflow-x-auto"

  prop preview_boundary_for_id, :any, default: nil
  prop preview_boundary_for_username, :any, default: nil
  prop preview_boundary_verbs, :list, default: []

  prop custom_emojis, :any, default: []

  @doc """
  Labels the composer's reading audience. Reply and quote overrides do not change the readers; mixed, excluded or otherwise overridden audiences remain custom.

      iex> group_audience_label(["members:private"], [], %{})
      "Group members only"

      iex> group_audience_label([{"local", "Ignored display name"}], [], %{})
      "Users of this instance"

      iex> group_audience_label(["public", "members:private"], [], %{})
      "Custom audience"

      iex> group_audience_label(["public"], ["excluded-circle"], %{})
      "Custom audience"
  """
  def group_audience_label(boundaries, exclusions, permissions) do
    group_audience_meta(boundaries, exclusions, permissions)
    |> e(:label, l("Custom audience"))
  end

  @doc """
  Uses the reading audience's preset icon, or a neutral shield when the audience is custom.

      iex> group_audience_icon(["members:private"], [], %{})
      "ph:lock-duotone"

      iex> group_audience_icon(["public"], [], %{})
      "ph:globe-duotone"

      iex> group_audience_icon(["public"], ["excluded-circle"], %{})
      "ph:shield-check-duotone"
  """
  def group_audience_icon(boundaries, exclusions, permissions) do
    group_audience_meta(boundaries, exclusions, permissions)
    |> e(:icon, "ph:shield-check-duotone")
  end

  @doc """
  Whether exclusions or reading overrides make the audience custom rather than a single preset. Reply and quote overrides don't change who can read.

      iex> custom_audience?([], %{"reply" => %{"circle-id" => :cannot}})
      false

      iex> custom_audience?([], %{"read" => %{"circle-id" => :cannot}})
      true
  """
  def custom_audience?(exclusions, permissions) when is_map(permissions),
    do: exclusions != [] or map_size(reading_overrides(permissions)) > 0

  # an unknown permissions shape stays custom, as in `group_audience_label/3`
  def custom_audience?(_, _), do: true

  defp reading_overrides(permissions),
    do: Map.drop(permissions, [:reply, :quote, "reply", "quote"])

  defp group_audience_meta([{@not_chosen, label}], _, _),
    do: %{label: label, icon: "ph:warning-duotone"}

  defp group_audience_meta(boundaries, [], permissions) when is_map(permissions) do
    case {List.wrap(boundaries), reading_overrides(permissions)} do
      {[{slug, _label}], overrides} when is_binary(slug) and map_size(overrides) == 0 ->
        group_audience_meta([slug], [], overrides)

      {["moderators"], overrides} when map_size(overrides) == 0 ->
        %{label: l("Group moderators only"), icon: "ph:shield-check-duotone"}

      {[slug], overrides} when is_binary(slug) and map_size(overrides) == 0 ->
        maybe_apply(Bonfire.Boundaries.Presets, :dimension_meta, [
          :default_content_visibility,
          slug
        ])

      _ ->
        nil
    end
  end

  defp group_audience_meta(_, _, _), do: nil

  @doc """
  Labels the supported reply ceilings; unknown choices keep the inherited label.

      iex> reply_audience_label("clone_context")
      "Same as original post"

      iex> reply_audience_label("reply_participants")
      "Original author and you"
  """
  def reply_audience_label([{@not_chosen, label}]), do: label
  def reply_audience_label([{audience, _} | _]), do: reply_audience_label(to_string(audience))
  def reply_audience_label([audience | _]), do: reply_audience_label(to_string(audience))
  def reply_audience_label("reply_members"), do: l("Group members")
  def reply_audience_label("reply_moderators"), do: l("Group moderators")
  def reply_audience_label("reply_participants"), do: l("Original author and you")
  def reply_audience_label(_), do: l("Same as original post")

  @doc """
  Stands in for an audience that was lost, until the person chooses one: Post stays off, and since it is no known boundary it would grant nobody.

      iex> audience_not_chosen?(not_chosen())
      true

      iex> audience_not_chosen?(["not_chosen"])
      true

      iex> audience_not_chosen?([{"public", "Public"}])
      false
  """
  def not_chosen, do: [{@not_chosen, l("Choose who can see this")}]

  @doc "Whether the audience was lost and not chosen again, see `not_chosen/0`. Takes the composer's audience, or the one its form sent."
  def audience_not_chosen?([{@not_chosen, _}]), do: true
  def audience_not_chosen?([@not_chosen]), do: true
  def audience_not_chosen?(_), do: false

  @doc """
  Whether a reply's audience was narrowed from the default (the original post's audience).

      iex> reply_audience_narrowed?([{"reply_participants", "Original author and you"}])
      true

      iex> reply_audience_narrowed?([{:clone_context, "Same as original post"}])
      false
  """
  def reply_audience_narrowed?([{audience, _} | _]), do: reply_audience_narrowed?([audience])

  def reply_audience_narrowed?([audience | _]),
    do: to_string(audience) in ["reply_members", "reply_moderators", "reply_participants"]

  def reply_audience_narrowed?(_), do: false

  @doc """
  Whether a personal post's boundary is the public default (nothing chosen also means public).

      iex> public_audience?([{"public", "Public"}])
      true

      iex> public_audience?([])
      true

      iex> public_audience?([{"local", "Local"}])
      false
  """
  def public_audience?(to_boundaries) do
    case List.last(List.wrap(to_boundaries)) do
      nil -> true
      {slug, _} -> to_string(slug) == "public"
      slug when is_binary(slug) or is_atom(slug) -> to_string(slug) == "public"
      _ -> false
    end
  end

  @doc "Whether the composer is scoped to a named group or topic, which then decides the post's visibility choices."
  def group_context?(context_group) do
    case e(context_group, :name, nil) do
      name when is_binary(name) and name != "" -> true
      _ -> false
    end
  end

  @doc "Whether the composer is scoped to a topic inside a group, not the group itself."
  def topic_context?(%{id: id, group_id: group_id}) when is_binary(group_id), do: id != group_id
  def topic_context?(_), do: false

  @doc """
  Who can see the post, for the keyboard summary line; same source as the audience chip.

      iex> summary_audience_label(["members:private"], [], [], %{}, %{name: "Cooks"})
      "Group members only"

      iex> summary_audience_label(["public"], ["circle-id"], [], %{}, nil)
      "Specific circles"
  """
  def summary_audience_label(
        to_boundaries,
        to_circles,
        exclude_circles,
        verb_permissions,
        context_group
      ) do
    cond do
      group_context?(context_group) ->
        group_audience_label(to_boundaries, exclude_circles, verb_permissions)

      name =
          maybe_apply(Bonfire.UI.Boundaries.SetBoundariesButtonLive, :clone_context, [
            to_boundaries
          ]) ->
        name

      custom_audience?(exclude_circles, verb_permissions) ->
        group_audience_label(to_boundaries, exclude_circles, verb_permissions)

      to_circles not in [nil, []] ->
        l("Specific circles")

      true ->
        e(
          maybe_apply(Bonfire.Boundaries.Presets, :for_preset, [
            List.last(List.wrap(to_boundaries))
          ]),
          :label,
          nil
        ) ||
          l("Custom audience")
    end
  end

  @doc """
  The icon for `summary_audience_label/5`.

      iex> summary_audience_icon(["members:private"], [], [], %{}, %{name: "Cooks"})
      "ph:lock-duotone"

      iex> summary_audience_icon(["public"], ["circle-id"], [], %{}, nil)
      "ph:circles-three"
  """
  def summary_audience_icon(
        to_boundaries,
        to_circles,
        exclude_circles,
        verb_permissions,
        context_group
      ) do
    cond do
      group_context?(context_group) or custom_audience?(exclude_circles, verb_permissions) ->
        group_audience_icon(to_boundaries, exclude_circles, verb_permissions)

      maybe_apply(Bonfire.UI.Boundaries.SetBoundariesButtonLive, :clone_context, [to_boundaries]) ->
        "ph:shield-check-duotone"

      to_circles not in [nil, []] ->
        "ph:circles-three"

      true ->
        e(
          maybe_apply(Bonfire.Boundaries.Presets, :for_preset, [
            List.last(List.wrap(to_boundaries))
          ]),
          :icon,
          nil
        ) ||
          "ph:gear-six-duotone"
    end
  end

  @doc """
  Where the post goes, for the summary line: the topic, the group, or your profile, as the destination chip.

      iex> summary_destination_label(%{id: "t", group_id: "g", group_name: "Cooks", name: "Recipes"})
      "Recipes"

      iex> summary_destination_label(nil)
      "Your profile"
  """
  def summary_destination_label(context_group) do
    cond do
      topic_context?(context_group) ->
        context_group.name

      group_context?(context_group) ->
        e(context_group, :group_name, nil) || context_group.name

      true ->
        l("Your profile")
    end
  end

  @doc "Reply visibility choices, from the audiences validated when the reply was opened."
  def reply_audience_options(smart_input_opts, to_boundaries) do
    access_list = maybe_module(Bonfire.UI.Boundaries.GeneralAccessListLive)

    for audience <- e(smart_input_opts, :reply_audiences, ["clone_context"]) do
      %{
        id: audience,
        label: reply_audience_label(audience),
        selected?: !!(access_list && access_list.matches?(to_boundaries, audience))
      }
    end
  end

  @doc "Visibility choices within the composer's group or topic."
  def group_audience_options(context_group, to_boundaries) do
    access_list = maybe_module(Bonfire.UI.Boundaries.GeneralAccessListLive)

    for audience <- e(context_group, :audiences, []) do
      %{
        id: audience,
        label: group_audience_label([audience], [], %{}),
        icon: group_audience_icon([audience], [], %{}),
        selected?: !!(access_list && access_list.matches?(to_boundaries, audience))
      }
    end
  end

  def post_content(object) do
    e(object, :post_content, nil) || object
  end

  @doc "Whether the post being replied to carries an image, for the excerpt's \"Photo\" tag (by type or file extension, as media previews decide)."
  def reply_peek_image?(activity, object) do
    (List.wrap(e(activity, :media, nil)) ++ List.wrap(e(object, :media, nil)))
    |> Enum.any?(
      &(maybe_apply(Bonfire.UI.Social.Activity.MediaLive, :is_image?, [
          e(&1, :path, nil),
          e(&1, :media_type, nil)
        ]) == true)
    )
  end

  @doc "Whether the post being replied to is a poll, for the excerpt's \"Poll\" tag."
  def reply_peek_poll?(activity, object),
    do:
      Bonfire.Common.Types.object_type(object || e(activity, :object, nil)) ==
        Bonfire.Poll.Question

  @doc "Whether the replied-to text is long enough to overflow the peek's line clamp (by visible text, not markup)."
  def reply_peek_long?(object) do
    case Bonfire.Common.Text.text_only(e(post_content(object), :html_body, nil)) do
      text when is_binary(text) -> String.length(text) > 220
      _ -> false
    end
  end

  def render(assigns) do
    assigns
    |> assign(:composer_policy, composer_policy(assigns))
    |> render_sface()
  end

  # what the where/who line needs (`ComposerPolicyControlsLive`), as one value every composer form forwards to `InputControlsLive`
  defp composer_policy(assigns) do
    assigns
    |> Map.take([
      :smart_input_opts,
      :showing_within,
      :to_boundaries,
      :to_circles,
      :exclude_circles,
      :verb_permissions,
      :boundary_preset,
      :preview_boundary_for_id,
      :preview_boundary_for_username,
      :preview_boundary_verbs,
      :context_id,
      :context_group,
      :event_target
    ])
    |> Map.put(:replying, replying?(assigns))
    |> Map.put(:type_policy, type_policy(assigns))
  end

  @doc "The policy dropdown the composer's create-object type declares (`SmartInputModule.smart_input_policy/3`), or nil. Not for replies or messages, nor in a group or topic, which have their own audience choices."
  def type_policy(assigns) do
    smart_input_opts = e(assigns, :smart_input_opts, nil) || %{}

    with false <- replying?(assigns),
         false <- group_context?(e(assigns, :context_group, nil)),
         module when not is_nil(module) <-
           LiveHandler.type_policy_module(e(smart_input_opts, :create_object_type, nil)) do
      module.smart_input_policy(
        smart_input_opts,
        e(assigns, :to_boundaries, nil),
        e(assigns, :__context__, nil)
      )
    else
      _ -> nil
    end
  end

  @doc """
  Whether the composer is currently scoped to a reply target.

  Used to switch the composer into "reply mode" (showing the replied-to
  context, hiding the create-type picker, relabelling the submit button).
  """
  def replying?(assigns) do
    is_map(e(assigns, :activity, nil)) or is_map(e(assigns, :reply_to_id, nil))
  end

  @doc """
  Display name and `@handle` of the author of the activity/object being
  replied to, for the "Replying to …" banner. Falls back gracefully when the
  subject can't be resolved (e.g. an id-only `reply_to_id`).
  """
  def reply_to_author(assigns) do
    subject = reply_to_subject(assigns)

    %{
      name: e(subject, :profile, :name, nil) || e(subject, :character, :username, nil),
      handle:
        maybe_apply(Bonfire.Me.Characters, :display_username, [subject, true],
          fallback_return: nil
        )
    }
  end

  @doc "Author of the object being replied to, or nil if it can't be resolved. The activity's subject stands in only when it wrote the object (or nothing says who did): on a liked or boosted card it is whoever reacted."
  def reply_to_subject(assigns) do
    object = e(assigns, :object, nil)
    subject = e(assigns, :activity, :subject, nil)
    creator_id = e(object, :created, :creator_id, nil) || e(object, :creator_id, nil)

    e(object, :created, :creator, nil) || e(object, :creator, nil) ||
      if(
        is_nil(creator_id) or
          creator_id == (e(assigns, :activity, :subject_id, nil) || id(subject)),
        do: subject
      )
  end
end
