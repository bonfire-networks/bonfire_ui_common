defmodule Bonfire.UI.Common.ImpressumLiveTest do
  @moduledoc "The footer tells the operator when a newer release is out at the stability stage they run, and stays quiet about less stable ones. The release check is `Bonfire.Common.ReleaseCheck`; the HTTP adapter is mocked, so the releases are made up here."
  # not async: sets the running version in the application env
  use Bonfire.UI.Common.ConnCase, async: false
  use Surface.LiveViewTest

  alias Bonfire.UI.Common.ImpressumLive
  alias Bonfire.Common.ReleaseCheck

  @github_url "https://api.github.com/repos/bonfire-networks/bonfire-app/releases"

  setup do
    previous = Application.fetch_env(:bonfire, :app_version)

    on_exit(fn ->
      case previous do
        {:ok, value} -> Application.put_env(:bonfire, :app_version, value)
        :error -> Application.delete_env(:bonfire, :app_version)
      end
    end)

    Bonfire.Common.Cache.remove("fetched_body:#{@github_url}")
    Process.put([:bonfire_common, ReleaseCheck, :enabled], true)
    Application.put_env(:bonfire, :app_version, "1.1.2")
    :ok
  end

  defp serve_github(tags) do
    body = Jason.encode!(Enum.map(tags, &%{"tag_name" => &1, "draft" => false}))
    Tesla.Mock.mock(fn %{url: @github_url} -> %Tesla.Env{status: 200, body: body} end)
  end

  defp render_impressum do
    assigns = %{}

    render_surface do
      ~F"""
      <ImpressumLive links={[]} />
      """
    end
    |> Floki.parse_fragment!()
  end

  test "shows a newer stable release to a stable instance" do
    serve_github(["v1.1.3", "v1.1.2"])

    assert Floki.text(Floki.find(render_impressum(), "[data-role=update_available]")) =~ "1.1.3"
  end

  test "does not show an alpha release to a stable instance" do
    serve_github(["v1.1.3-alpha.9", "v1.1.2"])

    doc = render_impressum()

    # the footer rendered, so the missing notice is not a failed render
    assert Floki.find(doc, "footer") != []
    assert Floki.find(doc, "[data-role=update_available]") == []
  end
end
