defmodule Bonfire.UI.Common.BackButtonTouchTargetTest do
  @moduledoc """
  The hit-area span is absolutely positioned, so whatever holds it needs `touch-target-expanded` to anchor it, whatever class the caller passes. Without it the span anchors to a far ancestor and steals clicks.
  """
  use Bonfire.UI.Common.ConnCase, async: true

  import Phoenix.LiveViewTest
  alias Bonfire.UI.Common.BackButtonLive

  defp render_back(opts) do
    render_component(
      &BackButtonLive.render/1,
      [class: "btn btn-ghost custom-caller-class", __context__: %{last_path: "/previous"}] ++ opts
    )
  end

  defp holder_of_hit_area(html) do
    [_, class] =
      Regex.run(
        ~r/<\w+\b[^>]*\bclass="([^"]*)"[^>]*>\s*<span class="touch-target-hit-area"/,
        html
      ) ||
        flunk("no element holds the hit-area span in: #{html}")

    class
  end

  for {name, opts} <- [
        preview: [type: :preview],
        patch: [back: "/some/path", patch: true],
        navigate: [back: "/some/path"],
        root: [back: true]
      ] do
    test "#{name} branch keeps touch-target-expanded with a caller class" do
      class = holder_of_hit_area(render_back(unquote(opts)))

      assert class =~ "custom-caller-class"
      assert class =~ "touch-target-expanded"
    end
  end
end
