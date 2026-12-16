defmodule Bonfire.UI.Common.SettingsLinksEditorLive do
  @moduledoc """
  Edits a list of links (`[%{name, url}]`) saved under `keys`, eg. the instance's community links.

  Removing a link saves the list at once; added and edited rows are saved with the Save button.

  Each link is a label and an address: a web address (`https://…`) or a page of this instance (`/about`). What is saved is checked by the type the key is declared with (eg. `{:list, :link}` with `max: 6` for the community links, `Bonfire.UI.Common.GuestBoardLive.community_links/0`): a link without a label, to any other kind of address (`Bonfire.Common.URIs.safe_link?/1`), or past the declared limit refuses the save, and its message shows as an error. With `max`, no more rows than that can be added (the site design Studio's Header tab uses the declared 6).

  After a save it pushes `site_studio:reload` for the Studio's preview, and assigns `unpublished: true` on the page (`{:assign, …}`, handled by `Bonfire.UI.Common.LiveHandlers`).
  """
  use Bonfire.UI.Common.Web, :stateful_component

  prop keys, :any, required: true
  prop scope, :any, default: :instance
  prop name, :string, default: nil

  @doc "Off when the name already shows around the field (a drill-in row's summary): kept for screen readers, hidden from view."
  prop show_name, :boolean, default: true
  prop description, :string, default: nil

  @doc "The most links that can be added and saved."
  prop max, :integer, default: nil

  @doc "Classes of the Save button."
  prop submit_class, :css_class, default: "btn btn-sm btn-primary"

  def update(assigns, socket) do
    socket = assign(socket, assigns)

    if socket.assigns[:links] do
      {:ok, socket}
    else
      links =
        if connected?(socket) do
          Bonfire.Common.Settings.get(assigns.keys, [], scope: assigns.scope)
          |> Bonfire.UI.Common.WidgetCommunityLinksLive.normalize_links(as: :map)
        else
          []
        end

      {:ok, assign(socket, links: links)}
    end
  end

  def handle_event("add_link", _, socket) do
    if is_nil(socket.assigns.max) or length(socket.assigns.links) < socket.assigns.max do
      {:noreply, assign(socket, links: socket.assigns.links ++ [%{name: "", url: ""}])}
    else
      {:noreply, socket}
    end
  end

  # removing saves at once, as a removed row that comes back on reload reads as a bug; rows typed but not yet saved are saved with it, and an invalid one refuses the removal too
  def handle_event("remove_link", %{"index" => index}, socket) do
    case Integer.parse(to_string(index)) do
      {index, ""} ->
        socket.assigns.links
        |> List.delete_at(index)
        |> Enum.reject(&(&1.name == "" and &1.url == ""))
        |> save(socket)

      _ ->
        {:noreply, socket}
    end
  end

  # keeps typed rows in assigns, so adding or removing one keeps the others
  def handle_event("change_links", params, socket) do
    {:noreply, assign(socket, links: links_from(params, keep_empty: true))}
  end

  # rows left blank are dropped; the rest are checked by the key's declared type when saved (a list type also replaces what is stored rather than merging into it)
  def handle_event("save_links", params, socket), do: params |> links_from() |> save(socket)

  defp save(links, socket) do
    case Bonfire.Common.Settings.put(socket.assigns.keys, links,
           scope: socket.assigns.scope,
           socket: socket
         ) do
      {:ok, settings} ->
        send(self(), {:assign, unpublished: true})

        {:noreply,
         socket
         # the folded row around the links shows how many, and renders with the page
         |> maybe_send_context(settings)
         |> assign(links: links)
         |> Phoenix.LiveView.push_event("site_studio:reload", %{})
         |> assign_flash(:info, l("Links saved"))}

      {:error, message} when is_binary(message) ->
        {:noreply, socket |> assign(links: links) |> assign_flash(:error, message)}

      _error ->
        {:noreply,
         socket |> assign(links: links) |> assign_flash(:error, l("Could not save links"))}
    end
  end

  # rows as the form sends them (`links[i][name]`, `links[i][url]`), in order; anything else is skipped
  defp links_from(params, opts \\ []) do
    case params["links"] do
      %{} = rows -> rows
      _ -> %{}
    end
    |> Enum.flat_map(fn
      {i, %{} = link} ->
        case Integer.parse(i) do
          {i, ""} -> [{i, link}]
          _ -> []
        end

      _ ->
        []
    end)
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.map(fn {_i, link} ->
      %{
        name: String.trim(to_string(link["name"] || "")),
        url: String.trim(to_string(link["url"] || ""))
      }
    end)
    |> then(fn links ->
      if opts[:keep_empty], do: links, else: Enum.reject(links, &(&1.name == "" and &1.url == ""))
    end)
  end
end
