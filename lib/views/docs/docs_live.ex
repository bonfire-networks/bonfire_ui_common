defmodule Bonfire.UI.Common.DocsLive do
  @moduledoc "Shows a docs page (see `Bonfire.Common.Docs.page/1`) in the Bonfire layout, with each live example link replaced by the real component (see `Bonfire.UI.Common.LiveExampleLive`). Guests can read it."
  use Bonfire.UI.Common.Web, :live_view

  alias Bonfire.Common.Docs

  on_mount {LivePlugs, [Bonfire.UI.Me.LivePlugs.LoadCurrentUser]}

  def mount(%{"page" => name}, _session, socket) do
    case Docs.page(name) do
      {:ok, markdown} ->
        {:ok, assign(socket, page_title: name, parts: Docs.example_parts(markdown))}

      {:error, :not_found} ->
        raise Bonfire.Fail, :not_found
    end
  end

  def render(assigns) do
    ~H"""
    <article class="prose max-w-none p-4">
      <%= for {part, index} <- Enum.with_index(@parts) do %>
        <%= case part do %>
          <% {:html, html} -> %>
            {Phoenix.HTML.raw(html)}
          <% {:example, examples, example} -> %>
            <.live_component
              module={Bonfire.UI.Common.LiveExampleLive}
              id={"live_example_#{index}"}
              examples={examples}
              example={example}
            />
        <% end %>
      <% end %>
    </article>
    """
  end
end
