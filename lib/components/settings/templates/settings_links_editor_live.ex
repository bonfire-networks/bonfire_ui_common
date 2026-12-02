defmodule Bonfire.UI.Common.SettingsLinksEditorLive do
  @moduledoc """
  Edits a list of links (`[%{name, url}]`) saved under `keys`, eg. the instance's community links.

  Each link is a label and an address: a web address (`https://…`) or a page of this instance (`/about`). Only those two kinds of address are saved (`Bonfire.Common.URIs.safe_link?/1`): whatever is typed here becomes a link on guest pages. With `max`, no more links than that can be added or saved (the site design Studio's Header tab uses 6).

  After a save it pushes `site_studio:reload` for the Studio's preview, and assigns `unpublished: true` on the page (`{:assign, …}`, handled by `Bonfire.UI.Common.LiveHandlers`).
  """
  use Bonfire.UI.Common.Web, :stateful_component

  prop keys, :any, required: true
  prop scope, :any, default: :instance
  prop name, :string, default: nil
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

  def handle_event("remove_link", %{"index" => index}, socket) do
    case Integer.parse(to_string(index)) do
      {index, ""} ->
        {:noreply, assign(socket, links: List.delete_at(socket.assigns.links, index))}

      _ ->
        {:noreply, socket}
    end
  end

  # keeps typed rows in assigns, so adding or removing one keeps the others
  def handle_event("change_links", params, socket) do
    {:noreply, assign(socket, links: links_from(params, keep_empty: true))}
  end

  def handle_event("save_links", params, socket) do
    links = links_from(params)
    max = socket.assigns.max

    cond do
      Enum.any?(links, &(&1.name == "")) ->
        {:noreply,
         socket
         |> assign(links: links)
         |> assign_flash(:error, l("Every link needs a label"))}

      not Enum.all?(links, &Bonfire.Common.URIs.safe_link?(&1.url)) ->
        {:noreply,
         socket
         |> assign(links: links)
         |> assign_flash(
           :error,
           l(
             "A link must go to an address starting with http(s):// or to a page here, like /about"
           )
         )}

      max && length(links) > max ->
        {:noreply,
         socket
         |> assign(links: links)
         |> assign_flash(:error, l("Up to %{max} links", max: max))}

      true ->
        save(socket, links)
    end
  end

  defp save(socket, links) do
    # `replace: true`: links stored in the config's own shape (a name → address object) would otherwise win the merge over the new list
    case Bonfire.Common.Settings.put(socket.assigns.keys, links,
           scope: socket.assigns.scope,
           socket: socket,
           replace: true
         ) do
      {:ok, _} ->
        send(self(), {:assign, unpublished: true})

        {:noreply,
         socket
         |> assign(links: links)
         |> Phoenix.LiveView.push_event("site_studio:reload", %{})
         |> assign_flash(:info, l("Links saved"))}

      _error ->
        {:noreply, assign_flash(socket, :error, l("Could not save links"))}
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
