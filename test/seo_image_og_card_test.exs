if Code.ensure_loaded?(Image) do
  defmodule Bonfire.UI.Common.SEOImageOgCardTest do
    use ExUnit.Case, async: false

    @moduletag :ui

    alias Bonfire.UI.Common.SEOImage

    # eg. an image-only post whose author was deleted: nothing to use as title, and this used to call itself forever. Runs in a task so that a loop fails the test instead of hanging the suite.
    test "a card is generated when there is no title, body or author" do
      id = "og_card_no_text_#{System.unique_integer([:positive])}"
      author_id = "og_card_no_text_author"
      on_exit(fn -> File.rm_rf!(Path.join(["data/uploads", author_id])) end)

      task = Task.async(fn -> SEOImage.generate_path(id, author_id, nil, nil, nil) end)

      assert {:ok, path} = Task.yield(task, 10_000) || Task.shutdown(task, :brutal_kill),
             "generating the card did not finish"

      assert is_binary(path), "no card was generated"
      assert {:ok, img} = Image.open(path)
      assert {1200, 600} == {Image.width(img), Image.height(img)}
    end

    # the generated Open Graph card of a post (the path `PostContentSEO.build/2` takes): our own SVG template, rasterised by libvips, written as a PNG
    test "generates a 1200x600 PNG card with libvips' untrusted loaders blocked as at boot" do
      block_untrusted_loaders_as_at_boot()
      assert System.get_env("VIPS_BLOCK_UNTRUSTED") in ["TRUE", "true", "1"]

      id = "og_card_test_#{System.unique_integer([:positive])}"
      author_id = "og_card_test_author"
      on_exit(fn -> File.rm_rf!(Path.join(["data/uploads", author_id])) end)

      path =
        SEOImage.generate_path(id, author_id, "A title for the card", "Some body text", "Author")

      assert is_binary(path), "no card was generated"
      assert File.regular?(path)
      assert {:ok, img} = Image.open(path)
      assert {1200, 600} == {Image.width(img), Image.height(img)}
      assert <<137, 80, 78, 71, _::binary>> = File.read!(path)
    end

    # the text is user content, placed in an SVG (XML) template: an `&` or `<` left as-is makes the SVG invalid
    test "a card is generated for text with XML special characters" do
      {id, author_id} = card_ids()

      path = SEOImage.generate_path(id, author_id, "Tom & Jerry <3", "a < b & c > d", "A & B")

      assert is_binary(path), "no card was generated"
      assert {:ok, img} = Image.open(path)
      assert {1200, 600} == {Image.width(img), Image.height(img)}
    end

    # a crawler re-requesting a post whose card fails must not pay for the render again each time
    test "a failed render is not retried right away" do
      {id, author_id} = card_ids()
      dir = Path.join(["data/uploads", author_id, "og_previews"])
      File.mkdir_p!(dir)

      # control, positive first: a writable directory gives a card for another post
      assert is_binary(
               SEOImage.generate_path("#{id}_control", author_id, "A title", "Body", "Author")
             )

      File.chmod!(dir, 0o555)
      on_exit(fn -> File.chmod(dir, 0o755) end)
      assert nil == SEOImage.generate_path(id, author_id, "A title", "Body", "Author")

      # the cause is gone, but the failure is remembered for a while
      File.chmod!(dir, 0o755)
      assert nil == SEOImage.generate_path(id, author_id, "A title", "Body", "Author")
      refute File.exists?(Path.join(dir, "#{id}.png"))
    end

    # several first requests for the same post at once, eg. a crawler and a link preview
    test "concurrent first requests for a card all get the same complete PNG" do
      {id, author_id} = card_ids()

      paths =
        1..5
        |> Enum.map(fn _ ->
          Task.async(fn -> SEOImage.generate_path(id, author_id, "A title", "Body", "Author") end)
        end)
        |> Task.await_many(30_000)

      assert [path] = Enum.uniq(paths)
      assert is_binary(path)
      assert {:ok, img} = Image.open(path)
      assert {1200, 600} == {Image.width(img), Image.height(img)}

      assert [] == Path.wildcard(Path.join(Path.dirname(path), "*.*.png")),
             "a temporary file was left behind"
    end

    defp card_ids do
      id = "og_card_test_#{System.unique_integer([:positive])}"
      author_id = "og_card_test_author_#{System.unique_integer([:positive])}"
      on_exit(fn -> File.rm_rf!(Path.join(["data/uploads", author_id])) end)
      {id, author_id}
    end

    defp block_untrusted_loaders_as_at_boot do
      if Code.ensure_loaded?(Bonfire.Files.MediaEdit),
        do: apply(Bonfire.Files.MediaEdit, :block_untrusted_loaders, []),
        else:
          if(System.get_env("VIPS_BLOCK_UNTRUSTED") == nil,
            do: System.put_env("VIPS_BLOCK_UNTRUSTED", "TRUE")
          )
    end
  end
end
