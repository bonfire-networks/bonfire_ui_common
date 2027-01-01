defmodule Bonfire.UI.Common.WidgetOptionsLive do
  @moduledoc "What can be done with a widget in the settings' list (`Bonfire.UI.Common.WidgetRowsLive`), in the sheet its \"…\" opens: its own setting, Remove and, for the instance, its code for another site, and Edit and Delete for one an admin wrote."
  use Bonfire.UI.Common.Web, :stateless_component

  alias Bonfire.UI.Common.ReusableModalLive

  @doc "Unique on the page."
  prop id, :string, required: true

  @doc "From `Bonfire.UI.Common.Widgets.offered/3`."
  prop widget, :map, required: true

  @doc "The page it is on, eg. `Bonfire.Web.Views.HomeLive`."
  prop place, :atom, required: true

  @doc "The id of the list it is in, which gets the focus once it is deleted."
  prop list_id, :string, required: true

  @doc "`:instance` for the instance's widgets, else the viewer's own."
  prop scope, :any, default: nil

  defp remove_label(Bonfire.Web.Views.HomeLive), do: l("Remove from the homepage")
  defp remove_label(Bonfire.Web.Views.DashboardLive), do: l("Remove from the dashboard")
  defp remove_label(Bonfire.Web.Views.AboutLive), do: l("Remove from the About page")
  defp remove_label(_place), do: l("Remove")

  # the sheet closes first, giving the focus back to the list, where Undo then takes it
  defp remove_js(widget, context) do
    %{__context__: context}
    |> ReusableModalLive.modal_id()
    |> ReusableModalLive.close_js()
    |> JS.push("Bonfire.UI.Common.Widgets:remove", value: %{id: widget.id})
  end
end
