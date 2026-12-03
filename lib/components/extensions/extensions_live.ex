defmodule Bonfire.UI.Common.ExtensionsLive do
  use Bonfire.UI.Common.Web, :stateful_component
  # import Bonfire.Common.Extensions

  prop scope, :any, default: nil
  prop extensions_config, :boolean, default: false
  prop feature_extensions, :list, default: []
  prop ui, :list, default: []
  # prop schemas, :list, default: []
  # prop ecosystem_libs, :list, default: []
  # prop other_deps, :list, default: []

  prop settings_section_title, :string, default: "Bonfire extensions"

  def update(assigns, socket) do
    socket =
      socket
      |> assign(assigns)
      |> assign_new(:data, fn -> cached_data() end)

    # computed on the disconnected render too, so admins don't see the non-admin toggle before the socket connects
    {:ok,
     assign_new(socket, :can_instance_wide, fn ->
       maybe_apply(Bonfire.Boundaries, :can?, [socket, :toggle, :instance],
         fallback_return: false
       )
     end)}
  end

  def cached_data,
    do:
      (Cache.maybe_apply_cached({Bonfire.Common.Extensions, :data}, []) || [])
      |> Enum.map(fn
        %{app: app} = dep -> Map.put(dep, :extra, Bonfire.Common.ExtensionModule.extension(app))
        dep -> dep
      end)

  def with_extension_info(%{app: app} = dep),
    do: Map.put(dep, :extra, Bonfire.Common.ExtensionModule.extension(app))

  def with_extension_info(dep), do: dep
end
