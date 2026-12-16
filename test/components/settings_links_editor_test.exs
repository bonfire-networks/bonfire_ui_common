defmodule Bonfire.UI.Common.SettingsLinksEditorLiveTest do
  @moduledoc """
  Regression tests for `Bonfire.UI.Common.SettingsLinksEditorLive`.

  Reproduces reported bugs when deleting the default/seeded links:
    * deleting multiple rows and then clicking Save once does not remove them
    * deleting down to (or removing) the last remaining row does not persist
    * (control) deleting one row at a time and saving does work
  """
  use Bonfire.UI.Common.ConnCase, async: false

  use Bonfire.Common.Settings

  # a generated row of the Identity page, `{:list, :link}` (`GuestBoardLive.community_links/0`)
  @url "/settings/instance/identity"
  @keys [:ui, :theme, :instance_welcome, :links]
  @form ~s(form[phx-submit="save_links"])

  @seed_links [
    %{name: "Forum", url: "https://forum.example.com"},
    %{name: "Chat", url: "https://chat.example.com"},
    %{name: "Docs", url: "https://docs.example.com"}
  ]

  setup do
    # instance links are mirrored into the global Application env, which the sandbox doesn't roll back: put back what was there
    original = Bonfire.Common.Config.get(@keys)
    on_exit(fn -> Bonfire.Common.Config.put(@keys, original) end)

    account = fake_account!()
    admin = fake_admin!(account)
    conn = conn(user: admin, account: account)

    Settings.put(@keys, @seed_links, scope: :instance, skip_boundary_check: true)

    {:ok, conn: conn, admin: admin, account: account}
  end

  defp stored_links do
    Settings.get(@keys, [], scope: :instance)
    |> Bonfire.UI.Common.WidgetCommunityLinksLive.normalize_links(as: :map)
  end

  # the row's id, which the editor's own ids start with
  defp editor,
    do:
      "#" <>
        Bonfire.UI.Common.DeclaredSettingLive.dom_id(Bonfire.Common.Config.keys_tree(@keys))

  defp names(links), do: Enum.map(links, & &1.name)

  test "the folded row around the links shows how many are saved", %{conn: conn} do
    {:ok, view, _html} = live(conn, @url)
    folded = "#{editor()}_drill > summary"
    refute has_element?(view, folded, "1 link")

    remove_all_rows(view)
    add_row(view)

    view
    |> form(@form, %{"links" => %{"0" => %{"name" => "Only", "url" => "https://only.example"}}})
    |> render_submit()

    # drawn by the page, which the editor tells in a message: `render/1` waits for it
    render(view)
    assert has_element?(view, folded, "1 link")
  end

  describe "links stored as a name → address object (the config's shape)" do
    test "adding a link and saving replaces them with the list", %{conn: conn} do
      # cleared first: on top of the seed's list a keyword would be appended, not stored as an object
      Settings.delete(@keys, scope: :instance, skip_boundary_check: true)

      # stored before the key was declared as a list of links (`GuestBoardLive.community_links/0`), which now refuses this shape: written with the declaration left out of the registry, as `Bonfire.Common.SettingsDeclaredWriteTest` does
      registry = Bonfire.Common.ConfigSettingsRegistry
      declared = registry.cached_data()
      on_exit(fn -> :persistent_term.put(registry, declared) end)

      :persistent_term.put(
        registry,
        update_in(
          declared,
          [:declared, :exact],
          &Map.delete(&1, Bonfire.Common.Config.keys_tree(@keys))
        )
      )

      {:ok, _} =
        Settings.put(@keys, ["Old link": "https://old.example"],
          scope: :instance,
          skip_boundary_check: true
        )

      :persistent_term.put(registry, declared)

      {:ok, view, _html} = live(conn, @url)

      # whatever rows the instance shows now (its config defaults may be merged in), remove them all, then add two
      remove_all_rows(view)
      add_row(view)
      add_row(view)

      view
      |> form(@form, %{
        "links" => %{
          "0" => %{"name" => "Old link", "url" => "https://old.example"},
          "1" => %{"name" => "New link", "url" => "https://new.example"}
        }
      })
      |> render_submit()

      assert names(stored_links()) == ["Old link", "New link"]
    end
  end

  defp add_row(view), do: view |> element("#{editor()} [data-role=add_link]") |> render_click()

  defp remove_all_rows(view) do
    if has_element?(view, ~s(button[phx-value-index="0"])) do
      view |> element(~s(button[phx-value-index="0"])) |> render_click()
      remove_all_rows(view)
    end
  end

  describe "the seed renders" do
    test "all seeded links are shown in the editor", %{conn: conn} do
      {:ok, view, _html} = live(conn, @url)

      # the config default has a Forum and a Chat of its own: check the seed's rows, and only those
      for {link, i} <- Enum.with_index(@seed_links) do
        assert has_element?(view, "#{editor()}-name-#{i}[value='#{link.name}']")
        assert has_element?(view, "#{editor()}-url-#{i}[value='#{link.url}']")
      end

      refute has_element?(view, "#{editor()}-row-3")
    end
  end

  describe "editing rows" do
    test "adding a row keeps what was typed in the others", %{conn: conn} do
      {:ok, view, _html} = live(conn, @url)

      view
      |> form(@form, %{
        "links" => %{"0" => %{"name" => "Forum, renamed", "url" => "https://forum.example.com"}}
      })
      |> render_change()

      add_row(view)

      assert has_element?(view, "#{editor()}-name-0[value='Forum, renamed']")
      assert has_element?(view, "#{editor()}-row-3")
    end

    test "a link without a label isn't saved", %{conn: conn} do
      {:ok, view, _html} = live(conn, @url)

      view
      |> form(@form, %{"links" => %{"0" => %{"name" => "", "url" => "https://forum.example.com"}}})
      |> render_submit()

      assert render(view) =~ "every link needs a label"
      assert names(stored_links()) == ["Forum", "Chat", "Docs"]
    end

    test "addresses that would leave the instance or run script are refused", %{conn: conn} do
      {:ok, view, _html} = live(conn, @url)

      for bad <- ["javascript:alert(1)", "//evil.example", "/\\evil.example"] do
        view
        |> form(@form, %{"links" => %{"0" => %{"name" => "Bad", "url" => bad}}})
        |> render_submit()

        assert render(view) =~ "a link must go to an address"
      end

      assert names(stored_links()) == ["Forum", "Chat", "Docs"]
    end

    test "a hand-made event with rows it doesn't expect is ignored, not a crash", %{conn: conn} do
      {:ok, view, _html} = live(conn, @url)

      view
      |> element(@form)
      |> render_change(%{"links" => %{"x" => %{"name" => "No index"}, "1" => "not a row"}})

      assert has_element?(view, editor())
    end
  end

  describe "removing a row saves" do
    test "removing one row saves exactly the others, with no Save", %{conn: conn} do
      {:ok, view, _html} = live(conn, @url)

      view
      |> element(~s(#{editor()} button[phx-value-index="0"]))
      |> render_click()

      assert names(stored_links()) == ["Chat", "Docs"]
    end

    test "removing several rows saves each removal", %{conn: conn} do
      {:ok, view, _html} = live(conn, @url)

      # remove first two rows (index shifts to 0 after each removal)
      view |> element(~s(button[phx-value-index="0"])) |> render_click()
      view |> element(~s(button[phx-value-index="0"])) |> render_click()

      assert names(stored_links()) == ["Docs"]
    end

    # as on a dev instance: nothing saved, the links come from the config file's keyword list
    test "removing a link from the config's list stays removed after a reload and a restart",
         %{conn: conn} do
      Settings.delete(@keys, scope: :instance, skip_boundary_check: true)
      config_links = [Forum: "https://forum.example.com", Chat: "https://chat.example.com"]
      Bonfire.Common.Config.put(@keys, config_links)

      {:ok, view, _html} = live(conn, @url)
      view |> element(~s(#{editor()} button[phx-value-index="0"])) |> render_click()

      {:ok, view, _html} = live(conn, @url)
      refute has_element?(view, "#{editor()}-row-1")
      assert has_element?(view, "#{editor()}-name-0[value='Chat']")

      # as after a restart: the config file's list is back in Config, then boot loads the stored settings over it
      Bonfire.Common.Config.put(@keys, config_links)
      Bonfire.Common.Settings.LoadInstanceConfig.load_config()

      assert Bonfire.Common.Config.get(@keys)
             |> Bonfire.UI.Common.WidgetCommunityLinksLive.normalize_links(as: :map)
             |> names() == ["Chat"]
    end

    test "removing the last remaining row saves an empty list", %{conn: conn} do
      {:ok, view, _html} = live(conn, @url)

      remove_all_rows(view)

      assert stored_links() == []
    end
  end
end
