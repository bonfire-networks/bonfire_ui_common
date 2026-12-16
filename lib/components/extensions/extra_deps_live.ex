defmodule Bonfire.UI.Common.ExtraDepsLive do
  use Bonfire.UI.Common.Web, :stateless_component

  # its link in the settings nav (a link page, see `Bonfire.Common.Settings.declare_settings_category/2`)
  Bonfire.Common.Settings.declare_settings_category(:advanced_code,
    name: l("Libraries & licences"),
    parent: :advanced,
    link: "/settings/user/code",
    scopes: [:user],
    order: 8
  )

  Bonfire.Common.Settings.declare_settings_category(:advanced_instance_code,
    name: l("Libraries & licences"),
    parent: :advanced,
    link: "/settings/instance/code",
    scopes: [:instance],
    order: 8
  )

  # import Bonfire.Common.Extensions

  prop scope, :any, default: nil

  # prop feature_extensions, :list, default: []
  prop ui, :list, default: []
  prop schemas, :list, default: []
  prop ecosystem_libs, :list, default: []
  prop other_deps, :list, default: []

  prop settings_section_title, :string, default: "Data Schema & Libraries"

  def render(assigns) do
    if socket_connected?(assigns) do
      assigns
      |> assign_new(:data, fn -> cached_data() end)
      |> assign_new(:can_instance_wide, fn ->
        maybe_apply(Bonfire.Boundaries, :can?, [assigns[:__context__], :toggle, :instance],
          fallback_return: false
        )
      end)
      |> render_sface()
    else
      assigns
      |> assign_new(:data, fn ->
        []
        cached_data()
      end)
      |> assign_new(:can_instance_wide, fn -> nil end)
      |> render_sface()
    end
  end

  def cached_data, do: Cache.maybe_apply_cached({Bonfire.Common.Extensions, :data}, [])
end
