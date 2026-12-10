defmodule Bonfire.UI.Common.UploadButtonLimitTest do
  @moduledoc "The composer's attach button stops taking files at the instance's limit of uploads per post (`[Bonfire.UI.Common.SmartInputLive, :max_uploads]`, the same limit the upload itself enforces as `max_entries`): a member's own stored value for that key does not change it."
  use Bonfire.UI.Common.ConnCase, async: false
  @moduletag :ui

  import Ecto.Query, only: [from: 2]

  alias Bonfire.Common.Settings
  alias Bonfire.UI.Common.InputControlsLive
  alias Phoenix.LiveView.UploadConfig
  alias Phoenix.LiveView.UploadEntry

  @ref "phx-upload-limit-test"

  # set in `config/bonfire_ui_common.exs`, and used as the upload's `max_entries` too
  @instance_limit 4

  setup do
    me = fake_user!(fake_account!())
    %{me: me}
  end

  # as `allow_upload(:files, ...)` builds it, with `count` picked files
  defp uploads(count) do
    entries =
      for i <- 1..count//1 do
        %UploadEntry{
          ref: "#{i}",
          upload_ref: @ref,
          upload_config: :files,
          client_name: "file#{i}.txt",
          client_type: "text/plain",
          progress: 0
        }
      end

    %{
      files: %UploadConfig{
        name: :files,
        ref: @ref,
        max_entries: @instance_limit,
        accept: :any,
        entries: entries
      }
    }
  end

  defp attach_button_disabled?(user, count) do
    html =
      render_component(&InputControlsLive.render/1, %{
        uploads: uploads(count),
        default: [],
        __context__: %{current_user: user}
      })

    [label] =
      html
      |> Floki.parse_document!()
      |> Floki.find(~s(label[for="#{@ref}"]))

    Floki.attribute(label, "disabled") != []
  end

  # written into the member's settings row directly (as in `SettingsUnreadableRowTest`), since `Settings.put` refuses this instance-only key at user scope
  defp plant_own_value(me, value) do
    # an undeclared key, so the member's row exists to merge into
    {:ok, _} = Settings.put([:ui, :upload_limit_probe], "x", current_user: me)

    json =
      Jason.encode!(%{
        "bonfire_ui_common" => %{
          "Elixir.Bonfire.UI.Common.SmartInputLive" => %{"max_uploads" => value}
        }
      })

    {1, _} =
      Bonfire.Common.Config.repo().update_all(
        from(s in Bonfire.Data.Identity.Settings,
          where: s.id == ^me.id,
          update: [
            set: [
              json:
                fragment(
                  "to_jsonb(((? #>> '{}')::jsonb || (?::text)::jsonb)::text)",
                  s.json,
                  ^json
                )
            ]
          ]
        ),
        []
      )

    Bonfire.Me.Users.get_current(me.id)
  end

  test "control: with the instance's limit of files picked, the button is disabled", %{me: me} do
    assert attach_button_disabled?(me, @instance_limit)
    refute attach_button_disabled?(me, @instance_limit - 1)
  end

  # reading the key at the viewer's user scope would let a member's own value raise the cap
  test "a member's own stored value does not raise the instance's limit on the button", %{me: me} do
    me = plant_own_value(me, 10)

    assert Settings.get([Bonfire.UI.Common.SmartInputLive, :max_uploads], nil, current_user: me) ==
             10,
           "precondition: the member's own value is stored and read back at user scope"

    assert attach_button_disabled?(me, @instance_limit),
           "with #{@instance_limit} files picked the button should be disabled, as the upload itself refuses a #{@instance_limit + 1}th"
  end
end
