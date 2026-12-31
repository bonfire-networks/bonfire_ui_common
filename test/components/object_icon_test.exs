defmodule Bonfire.UI.Common.ObjectIconTest do
  @moduledoc "Which icon stands for an object, and the shape of an icon by its name."
  use Bonfire.UI.Common.ConnCase, async: true

  alias Bonfire.Data.Social.Post
  alias Bonfire.UI.Common.ObjectIcon

  defp person, do: %Bonfire.Data.Identity.User{id: Needle.UID.generate()}

  # an event and an article are in extensions that a flavour may not have
  defp names do
    [
      person: ObjectIcon.name(person()),
      group: ObjectIcon.name(%Bonfire.Classify.Category{type: :group}),
      topic: ObjectIcon.name(%Bonfire.Classify.Category{type: :topic}),
      post: ObjectIcon.name(%Post{}),
      comment: ObjectIcon.name(%Post{}, reply?: true),
      invite: ObjectIcon.name(:invite)
    ] ++
      for {kind, schema} <- [event: Bonfire.Gatherings.Event, article: Bonfire.Articles.Article],
          Code.ensure_loaded?(schema),
          do: {kind, ObjectIcon.name(nil, object_type: schema)}
  end

  test "each kind of object has an icon of its own" do
    names = names()

    assert Enum.all?(names, fn {_kind, name} -> is_binary(name) end)
    assert names |> Keyword.values() |> Enum.uniq() |> length() == length(names)
  end

  test "each of those icons has a shape to draw" do
    for {kind, name} <- names() do
      assert "<svg " <> _ = ObjectIcon.svg(name), "no shape for #{kind} (#{name})"
    end
  end

  test "an organisation has none, unlike a person" do
    assert ObjectIcon.name(person())
    assert ObjectIcon.name(Map.put(person(), :shared_user, %Bonfire.Data.SharedUser{})) == nil
  end

  test "a type without an icon has none, so its QR code is a whole one" do
    # control: a type that has one
    assert ObjectIcon.name(nil, object_type: Post)

    assert ObjectIcon.name(nil, object_type: Bonfire.Data.Social.Circle) == nil
    link = "https://example.local/1"

    assert Bonfire.Common.QRCode.svg(link, icon: ObjectIcon.svg(nil)) ==
             Bonfire.Common.QRCode.svg(link)
  end

  test "someone whose account isn't loaded far enough to tell counts as a person" do
    user = person()
    assert %Ecto.Association.NotLoaded{} = user.shared_user
    assert ObjectIcon.name(user) == ObjectIcon.name(Map.put(user, :shared_user, nil))
  end

  test "an icon that isn't in the compiled set has no shape" do
    assert ObjectIcon.svg("ph:no-such-icon") == nil
    assert ObjectIcon.svg("") == nil
    assert ObjectIcon.svg(nil) == nil
  end
end
