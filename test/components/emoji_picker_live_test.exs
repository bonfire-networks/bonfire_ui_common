# SPDX-License-Identifier: AGPL-3.0-only
defmodule Bonfire.UI.Common.EmojiPickerLiveTest do
  use Bonfire.UI.Common.ConnCase, async: true
  use Surface.LiveViewTest
  @moduletag :ui

  alias Bonfire.UI.Common.EmojiPickerLive

  doctest EmojiPickerLive, import: true

  test "the plain text box, used without a rich editor, takes a picked emoji" do
    assigns = %{}

    html =
      render_surface do
        ~F"""
        <Bonfire.UI.Common.WriteEditorLive smart_input_opts={%{wysiwyg: false}} />
        """
      end

    assert html =~ ~r/<textarea[^>]*data-insert-at-cursor/
  end
end
