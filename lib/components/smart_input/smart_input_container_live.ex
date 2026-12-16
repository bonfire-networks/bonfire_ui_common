defmodule Bonfire.UI.Common.SmartInputContainerLive do
  use Bonfire.UI.Common.Web, :stateful_component
  alias Bonfire.UI.Common.SmartInputLive

  Settings.declare_settings_category(:posting,
    name: l("Content & posting"),
    description: l("Limits on what members can write and attach."),
    parent: :content,
    order: 5
  )

  prop reply_to_id, :any, default: nil
  prop reply_to_boundary, :any, default: nil
  prop as_icon, :boolean, default: false
  prop context_id, :string, default: nil, required: false
  prop smart_input_component, :atom, default: nil
  prop open_boundaries, :boolean, default: false
  prop to_boundaries, :any, default: nil
  prop boundary_preset, :any, default: nil
  prop selected_cover, :any, default: nil
  prop to_circles, :list, default: []
  # nil = not given (PersistentLive's re-render), see keep_unless_given/2
  prop exclude_circles, :list, default: nil
  prop verb_permissions, :map, default: nil
  prop without_icon, :boolean, default: false
  prop mentions, :list, default: []
  prop context_group, :any, default: nil
  prop smart_input_opts, :map, default: %{}
  prop showing_within, :atom, default: nil
  prop activity, :any, default: nil
  # prop hide_smart_input, :boolean, default: false
  prop object, :any, default: nil
  prop activity_inception, :any, default: nil
  prop quoted_object, :any, default: nil
  prop quoted_url, :string, default: nil

  # what is quoted's loaded boundary, so its preview shows it (as `reply_to_boundary` does for what is replied to)
  prop quoted_boundary, :any, default: nil
  # prop title_open, :boolean, default: nil
  prop title_prompt, :string, default: nil
  prop preloaded_recipients, :list, default: nil

  # prop thread_mode, :atom, default: nil
  prop page, :any, default: nil
  prop composer_class, :css_class, default: nil
  # prop without_sidebar, :string, default: nil
  prop reset_smart_input, :boolean, default: false
  prop boundaries_modal_id, :string, default: :sidebar_composer
  prop preview_boundary_for_id, :any, default: nil
  prop preview_boundary_for_username, :any, default: nil
  prop preview_boundary_verbs, :list, default: []

  # Draft state lives only here, written by this component's own events (validate, cancel-upload,
  # discard) and cleared by a reset. The template puts `input_status` into the opts it renders, over
  # any copy that came back down through PersistentLive, so a stale copy is never read.
  data input_status, :atom, default: nil
  data has_draft_content, :boolean, default: nil

  def mount(socket),
    do:
      {:ok,
       socket
       |> maybe_setup_uploads()}

  def maybe_setup_uploads(socket) do
    max_file_size =
      (Bonfire.Common.Utils.maybe_apply(
         Bonfire.Files.VideoUploader,
         :max_file_size,
         [],
         fallback_return: nil
       ) ||
         Bonfire.Common.Utils.maybe_apply(
           Bonfire.Files.DocumentUploader,
           :max_file_size,
           [],
           fallback_return: nil
         ) ||
         Bonfire.Common.Utils.maybe_apply(
           Bonfire.Files.ImageUploader,
           :max_file_size,
           [],
           fallback_return: nil
         ) || 20_000_000)
      |> debug("max_file_size")

    maybe_setup_uploads(socket, max_file_size)
  end

  def maybe_setup_uploads(socket, max_file_size) do
    socket
    |> assign(
      trigger_submit: false,
      uploaded_files: []
    )
    |> allow_upload(:files,
      accept:
        Config.get_ext(
          :bonfire_files,
          :all_allowed_media_types,
          ~w(.jpg .png)
        ),
      # make configurable
      max_file_size: max_file_size,
      max_entries:
        Config.declare_and_get(
          [
            category: :posting,
            name: l("Maximum number of files one can attach to a post or other activity"),
            scopes: [:instance],
            access: [read: :edit],
            type: :integer,
            # `allow_upload/3` raises on a `max_entries` below 1, crashing the composer
            min: 1
          ],
          [Bonfire.UI.Common.SmartInputLive, :max_uploads],
          4
        ),
      auto_upload: false
      # progress: &handle_progress/3
    )
  end

  # Handle targeted updates from SelectRecipientsLive - only modify specific field
  def update(%{update_field: field, field_value: value, preserve_state: true}, socket) do
    {:ok, socket |> assign(field, value) |> assign(reset_smart_input: false)}
  end

  # draft status validated on a type component's own socket (see `SmartInput.LiveHandler`'s validate)
  def update(%{draft_status: draft}, socket), do: {:ok, assign(socket, draft)}

  # Merge smart_input_opts when both old and new are maps
  def update(
        %{smart_input_opts: new_smart_input_opts} = assigns,
        %{assigns: %{smart_input_opts: old_smart_input_opts}} = socket
      )
      when is_map(new_smart_input_opts) and is_map(old_smart_input_opts) do
    clear_reply_data =
      Map.get(assigns, :clear_reply_data, false) ||
        Map.get(new_smart_input_opts, :clear_reply_data, false)

    base_opts =
      if clear_reply_data do
        Map.drop(
          old_smart_input_opts,
          Bonfire.UI.Common.SmartInput.LiveHandler.reply_context_keys()
        )
      else
        old_smart_input_opts
      end

    merged_opts = Map.merge(base_opts, new_smart_input_opts)
    reset_value = Map.get(assigns, :reset_smart_input, false)

    # When reset is requested via fallback path, ask parent LiveView to push events
    if reset_value and !assigns[:reset_events_pushed],
      do: send(self(), {:push_smart_input_reset_events})

    # Skip re-render + boundary prep when the merge is a no-op (e.g. most
    # page navigations, which forward an empty layout-default opts map).
    if merged_opts == old_smart_input_opts and not reset_value and
         map_size(new_smart_input_opts) == 0 do
      {:ok, socket}
    else
      {:ok,
       socket
       |> prepare_boundary_assigns()
       |> assign(preserve_reply_state(keep_unless_given(assigns, socket), socket))
       |> assign(:smart_input_opts, merged_opts)
       |> assign(:reset_smart_input, reset_value)
       |> maybe_clear_draft(reset_value)}
    end
  end

  # Default update handler
  def update(assigns, socket) do
    reset_value = Map.get(assigns, :reset_smart_input, false)

    # When reset is requested via fallback path (not through PersistentLive's handle_info),
    # ask parent LiveView to push events since LiveComponents cannot push_event directly
    if reset_value and !assigns[:reset_events_pushed],
      do: send(self(), {:push_smart_input_reset_events})

    # Custom emojis are loaded lazily when the emoji picker is opened
    {:ok,
     socket
     |> assign(preserve_reply_state(keep_unless_given(assigns, socket), socket))
     |> prepare_boundary_assigns()
     |> assign(reset_smart_input: reset_value, custom_emojis: "[]")
     |> maybe_clear_draft(reset_value)}
  end

  # a reset (a post published, a draft discarded) ends the draft
  defp maybe_clear_draft(socket, true),
    do: Bonfire.UI.Common.SmartInput.LiveHandler.clear_draft_status(socket)

  defp maybe_clear_draft(socket, _), do: socket

  # Preserve reply state fields if they exist and incoming values are nil
  # This ensures minimize/maximize doesn't clear the reply_to state
  # Unless clear_reply_data: true is set (from remove_data handler or smart_input_opts)
  defp preserve_reply_state(assigns, socket) do
    # Check for clear_reply_data flag at top level or inside smart_input_opts
    clear_reply_data =
      Map.get(assigns, :clear_reply_data, false) ||
        e(assigns, :smart_input_opts, :clear_reply_data, false)

    # If clear_reply_data flag is set, don't preserve (allow clearing)
    if clear_reply_data do
      assigns
    else
      assigns
      |> maybe_preserve_assign(:activity, e(assigns(socket), :activity, nil))
      |> maybe_preserve_assign(:object, e(assigns(socket), :object, nil))
      |> maybe_preserve_assign(:reply_to_id, e(assigns(socket), :reply_to_id, nil))
      |> maybe_preserve_assign(:reply_to_boundary, e(assigns(socket), :reply_to_boundary, nil))
      |> maybe_preserve_assign(:to_boundaries, e(assigns(socket), :to_boundaries, nil))
      |> maybe_preserve_assign(:to_circles, e(assigns(socket), :to_circles, nil))
      |> maybe_preserve_assign(:quoted_object, e(assigns(socket), :quoted_object, nil))
      |> maybe_preserve_assign(:quoted_url, e(assigns(socket), :quoted_url, nil))
      |> maybe_preserve_assign(:quoted_boundary, e(assigns(socket), :quoted_boundary, nil))
    end
  end

  defp keep_unless_given(assigns, socket) do
    Enum.reduce([exclude_circles: [], verb_permissions: %{}], assigns, fn {key, default},
                                                                          assigns ->
      if is_nil(Map.get(assigns, key)),
        do: Map.put(assigns, key, e(assigns(socket), key, nil) || default),
        else: assigns
    end)
  end

  defp maybe_preserve_assign(assigns, _key, nil), do: assigns

  defp maybe_preserve_assign(assigns, key, existing_value) do
    # Preserve existing value if incoming is nil (e.g., during minimize/maximize)
    if Map.get(assigns, key) == nil do
      Map.put(assigns, key, existing_value)
    else
      assigns
    end
  end

  def handle_event(_action, _attrs, socket) do
    {:noreply, socket} |> prepare_boundary_assigns()
  end

  # the boundaries extension is optional: without it the socket is left as is
  defp prepare_boundary_assigns(socket) do
    if handler = maybe_module(Bonfire.Boundaries.LiveHandler) do
      handler.prepare_assigns(socket)
    else
      socket
    end
  end

  # Removed the handle_info handler to avoid conflicts with PersistentLive
end
