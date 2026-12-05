defmodule Bonfire.UI.Common.InputLabelGuardTest do
  @moduledoc """
  `.input` should render its own `<label>` wrapper only when a `label` is
  passed. Without it, an empty label wrapper shadows an external `<.label>`
  (the structure the Surface→LiveView Field conversion produces: a separate
  `<.label for={@id}>` sibling + the control). With the guard, the external
  label is the sole label and associates via `for`.
  """
  use Bonfire.UI.Common.ConnCase, async: true

  import Phoenix.LiveViewTest
  alias Bonfire.UI.Common.CoreComponents

  test "select with NO label renders no <label> element" do
    html =
      render_component(&CoreComponents.input/1, %{
        type: "select",
        id: "i",
        name: "n",
        options: [],
        value: nil
      })

    refute html =~ "<label"
  end

  test "select WITH a label renders one <label> containing it" do
    html =
      render_component(&CoreComponents.input/1, %{
        type: "select",
        id: "i",
        name: "n",
        options: [],
        value: nil,
        label: "Pick one"
      })

    assert html =~ "<label"
    assert html =~ "Pick one"
  end

  test "text input with NO label renders no <label> element" do
    html =
      render_component(&CoreComponents.input/1, %{type: "text", id: "i", name: "n", value: nil})

    refute html =~ "<label"
  end

  # the input's `aria-describedby` points at one id, which must hold every message and appear once in the page
  test "an input with several errors shows them all under one error id" do
    html =
      render_component(&CoreComponents.input/1, %{
        type: "text",
        id: "i",
        name: "n",
        value: nil,
        errors: ["too short", "already taken"]
      })

    assert html =~ ~s(aria-describedby="i-error")
    assert [_] = Regex.scan(~r/id="i-error"/, html)
    assert html =~ "too short"
    assert html =~ "already taken"
  end

  # nobody sees a hidden input, so it gets no wrapper or styling, but its errors still show: they're the only sign that whatever fills it in went wrong
  test "a hidden input renders the input without wrapper or classes, and its errors" do
    html =
      render_component(&CoreComponents.input/1, %{
        type: "hidden",
        id: "ciphertext",
        name: "content",
        value: "abc",
        errors: ["can't be blank"]
      })
      # the debug annotations HEEx adds around components in tests
      |> String.replace(~r/<!--.*?-->/s, "")
      |> String.trim()

    assert [input] = Regex.run(~r/^<input type="hidden"[^>]*>/, html)
    assert input =~ ~s(id="ciphertext")
    assert input =~ ~s(name="content")
    assert input =~ ~s(value="abc")
    refute input =~ "class="
    assert html =~ ~s(id="ciphertext-error")
    assert html =~ "can&#39;t be blank"
  end
end
