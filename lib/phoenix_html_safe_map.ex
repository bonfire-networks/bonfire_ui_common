defimpl Phoenix.HTML.Safe, for: Map do
  @moduledoc "Fallback for a template that renders a plain map (eg. a remote page's JSON-LD object where a string was expected): it shows the map's label (see `Bonfire.Common.Text.map_label/1`), escaped, or nothing, instead of crashing the page. It logs the map through `Untangle.err/2`, which raises in tests so they still catch the template. Structs and lists that hold a map are not covered: they don't dispatch here."
  use Untangle

  def to_iodata(map) do
    err(map, "A template tried to render a plain map, showing its label instead")

    map
    |> Bonfire.Common.Text.map_label()
    |> Phoenix.HTML.Safe.to_iodata()
  end
end
