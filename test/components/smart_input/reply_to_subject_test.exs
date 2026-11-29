defmodule Bonfire.UI.Common.SmartInput.ReplyToSubjectTest do
  # the author the reply excerpt names: the post's creator, never whoever liked or boosted the card replied from
  use ExUnit.Case, async: true
  @moduletag :ui

  alias Bonfire.UI.Common.SmartInputLive

  @author %{id: "author", profile: %{name: "Cy"}}
  @reactor %{id: "reactor", profile: %{name: "Ada"}}

  test "with the creator loaded, names the creator, not the subject of a like or boost" do
    assigns = %{
      activity: %{subject_id: "reactor", subject: @reactor},
      object: %{created: %{creator_id: "author", creator: @author}}
    }

    assert SmartInputLive.reply_to_subject(assigns) == @author
  end

  test "with only the creator's id, names the subject when it wrote the object" do
    assigns = %{
      activity: %{subject_id: "author", subject: @author},
      object: %{created: %{creator_id: "author"}}
    }

    assert SmartInputLive.reply_to_subject(assigns) == @author
  end

  test "with only the creator's id, names nobody rather than whoever liked or boosted it" do
    assigns = %{
      activity: %{subject_id: "reactor", subject: @reactor},
      object: %{created: %{creator_id: "author"}}
    }

    assert SmartInputLive.reply_to_subject(assigns) == nil
  end

  test "with no creator info at all, falls back to the activity's subject" do
    assigns = %{activity: %{subject_id: "author", subject: @author}, object: %{id: "post"}}

    assert SmartInputLive.reply_to_subject(assigns) == @author
  end
end
