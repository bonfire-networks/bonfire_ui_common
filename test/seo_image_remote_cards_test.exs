defmodule Bonfire.UI.Common.SEOImageRemoteCardsTest do
  @moduledoc """
  Deleting the link-preview cards made for remote posts, which instances generated before cards were limited to local posts (run by a migration).
  """
  use Bonfire.UI.Common.ConnCase, async: false
  @moduletag :ui

  import Bonfire.Posts.Fake, only: [fake_post!: 3]

  alias Bonfire.UI.Common.SEOImage

  test "deletes the cards of remote posts, and only those" do
    me = fake_user!()
    local = fake_post!(me, "public", %{post_content: %{html_body: "<p>local</p>"}})
    remote = fake_post!(me, "public", %{post_content: %{html_body: "<p>remote</p>"}})

    {:ok, _} =
      Bonfire.Federate.ActivityPub.Peered.save_canonical_uri(
        remote,
        "https://mocked.local/objects/#{id(remote)}"
      )

    dir = Path.join(["data/uploads", id(me), "og_previews"])
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf(Path.join(["data/uploads", id(me)])) end)

    local_card = Path.join(dir, "#{id(local)}.png")
    remote_card = Path.join(dir, "#{id(remote)}.png")
    # not a card named by an id, so not ours to judge
    other_file = Path.join(dir, "not-an-id.png")
    Enum.each([local_card, remote_card, other_file], &File.write!(&1, "png"))

    assert deleted = SEOImage.delete_remote_cards()

    # the positive first: what is not a remote post's card stays
    assert File.exists?(local_card)
    assert File.exists?(other_file)
    refute File.exists?(remote_card)
    assert is_integer(deleted) and deleted >= 1

    # safe to run again
    assert is_integer(SEOImage.delete_remote_cards())
    assert File.exists?(local_card)
  end
end
