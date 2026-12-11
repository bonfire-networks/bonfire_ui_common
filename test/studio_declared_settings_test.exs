defmodule Bonfire.UI.Common.StudioDeclaredSettingsTest do
  @moduledoc """
  The site design Studio's settings, as declared where visitors read them (`Bonfire.UI.Common.GuestBoardLive`, `NavSidebarLive`, `WidgetWelcomeLive`, `ThemeHelper`, `FontHelper`, and `Bonfire.Web.Views.HomeLive` for the guest Home's widgets): every write is cast to the declared type and checked against the declared scopes, whichever page writes it.

  Uses the app's own declarations from the registry, not planted ones (unlike `Bonfire.Common.SettingsDeclaredWriteTest`).
  """
  use Bonfire.UI.Common.ConnCase, async: false

  alias Bonfire.Common.Config
  alias Bonfire.Common.Settings

  @theme [:ui, :theme]
  @home Bonfire.Web.Views.HomeLive

  @written [
    @theme ++ [:guest_header],
    @theme ++ [:guest_corners],
    @theme ++ [:guest_announcement_on],
    @theme ++ [:guest_announcement],
    @theme ++ [:instance_name],
    @theme ++ [:instance_tagline],
    @theme ++ [:instance_image],
    @theme ++ [:instance_icon],
    @theme ++ [:instance_welcome, :description],
    @theme ++ [:instance_welcome, :links],
    @theme ++ [:accent],
    @theme ++ [:preferred],
    [:ui, :font_family],
    [@home, :include, :studio_test_widget],
    [@home, :area, :studio_test_widget],
    [:ui, :widget_order, :home_main_widgets]
  ]

  setup do
    # instance settings are mirrored into the global Application env, which the sandbox doesn't roll back: put back what was there
    originals = Map.new(@written, &{&1, Config.get(&1)})
    on_exit(fn -> Enum.each(originals, fn {keys, value} -> Config.put(keys, value) end) end)

    user = fake_user!(fake_account!())
    {:ok, user: user}
  end

  defp put_instance(keys, value),
    do: Settings.put(keys, value, scope: :instance, skip_boundary_check: true)

  defp put_user(keys, value, user),
    do: Settings.put(keys, value, scope: :user, current_user: user)

  defp stored(keys), do: Settings.get(keys, nil, scope: :instance)

  describe "the guest pages' branding (instance only)" do
    test "header layout and corners take only their listed values, stored as text" do
      assert {:ok, _} = put_instance(@theme ++ [:guest_header], :logo_left)
      assert stored(@theme ++ [:guest_header]) == "logo_left"

      assert {:error, message} = put_instance(@theme ++ [:guest_header], "sideways")
      assert message =~ "Header layout"

      assert {:ok, _} = put_instance(@theme ++ [:guest_corners], "round")
      assert {:error, message} = put_instance(@theme ++ [:guest_corners], "pointy")
      assert message =~ "Corners"
    end

    test "the announcement switch is a yes or no, and the announcement a text" do
      assert {:ok, _} = put_instance(@theme ++ [:guest_announcement_on], "false")
      assert stored(@theme ++ [:guest_announcement_on]) == false
      assert {:error, _} = put_instance(@theme ++ [:guest_announcement_on], "maybe")

      assert {:ok, _} = put_instance(@theme ++ [:guest_announcement], "Meet tonight")
    end

    test "name, headline and welcome text are texts" do
      assert {:ok, _} = put_instance(@theme ++ [:instance_name], "Anarres")
      assert {:ok, _} = put_instance(@theme ++ [:instance_tagline], "A place to meet")
      assert {:ok, _} = put_instance(@theme ++ [:instance_welcome, :description], "**Welcome**")
      assert stored(@theme ++ [:instance_welcome, :description]) == "**Welcome**"
    end

    test "banner and icon must be a web address or a path of this instance" do
      for key <- [:instance_image, :instance_icon] do
        assert {:ok, _} = put_instance(@theme ++ [key], " /data/uploads/banner.png ")
        assert stored(@theme ++ [key]) == "/data/uploads/banner.png"

        assert {:error, message} = put_instance(@theme ++ [key], "javascript:alert(1)")
        assert message =~ "must be the address of an image"
      end
    end

    test "header links are at most six links, each with a label and a safe address" do
      links = Enum.map(1..6, &%{name: "Link #{&1}", url: "https://example.org/#{&1}"})
      assert {:ok, _} = put_instance(@theme ++ [:instance_welcome, :links], links)

      assert {:error, message} =
               put_instance(
                 @theme ++ [:instance_welcome, :links],
                 links ++ [%{name: "Seventh", url: "/seventh"}]
               )

      assert message =~ "can have at most 6 items"

      assert {:error, _} =
               put_instance(@theme ++ [:instance_welcome, :links], [
                 %{name: "Bad", url: "javascript:alert(1)"}
               ])

      assert Bonfire.UI.Common.GuestBoardLive.max_header_links() == 6
    end

    test "a member can't set them for themselves", %{user: user} do
      assert {:error, message} = put_user(@theme ++ [:instance_name], "Mine", user)
      assert message =~ "can't be set here"

      assert {:error, _} = put_user(@theme ++ [:guest_header], "masthead", user)
    end
  end

  describe "the look (a member's own, or the instance's)" do
    test "accent is one of the theme's accents", %{user: user} do
      assert {:ok, _} = put_instance(@theme ++ [:accent], :moss)
      assert stored(@theme ++ [:accent]) == "moss"
      assert {:ok, _} = put_user(@theme ++ [:accent], "plum", user)

      assert {:error, message} = put_instance(@theme ++ [:accent], "pink")
      assert message =~ "blue, ember, moss, plum, ink"
    end

    test "appearance is stored as an atom, from a form's text", %{user: user} do
      assert {:ok, _} = put_instance(@theme ++ [:preferred], "dark")
      assert stored(@theme ++ [:preferred]) == :dark
      assert {:ok, _} = put_user(@theme ++ [:preferred], :custom, user)
      assert {:error, _} = put_instance(@theme ++ [:preferred], "sepia")
    end

    test "typeface is one of the fonts the config lists", %{user: user} do
      [font | _] = Config.get([:ui, :font_families])

      assert {:ok, _} = put_instance([:ui, :font_family], font)
      assert {:ok, _} = put_user([:ui, :font_family], font, user)

      assert {:error, message} = put_instance([:ui, :font_family], "Comic Sans")
      assert message =~ "Typeface"
    end
  end

  describe "the guest Home's widgets (keys built at runtime)" do
    test "a widget's switch, area and the order are checked", %{user: user} do
      assert {:ok, _} = put_instance([@home, :include, :studio_test_widget], "off")
      assert stored([@home, :include, :studio_test_widget]) == false
      assert {:error, _} = put_instance([@home, :include, :studio_test_widget], "maybe")

      # the guest Home is the instance's (`scopes: [:instance]`), so a profile can't set its widgets
      assert {:error, _} = put_user([@home, :include, :studio_test_widget], true, user)

      assert {:ok, _} = put_instance([@home, :area, :studio_test_widget], "main")

      assert {:error, _} =
               put_instance([@home, :area, :studio_test_widget], "no_atom_by_this_name_here")

      assert {:ok, _} = put_instance([:ui, :widget_order, :home_main_widgets], %{"feedback" => 0})
      assert {:error, _} = put_instance([:ui, :widget_order, :home_main_widgets], "feedback")
    end
  end
end
