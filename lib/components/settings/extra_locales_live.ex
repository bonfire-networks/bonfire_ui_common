defmodule Bonfire.UI.Common.ExtraLocalesLive do
  use Bonfire.UI.Common.Web, :stateful_component

  alias Bonfire.Common.Settings
  alias Bonfire.Common.Localise
  alias Bonfire.Common.Localise.Gettext.Coverage

  @doc """
  Component for managing extra locales (languages user understands).
  """
  prop label, :string, default: nil

  @doc "Read from the settings of `scope` when not given (as on a page generated from declarations)."
  prop extra_locales, :list, default: nil
  @doc "Read from the settings of `scope` when not given."
  prop primary_locale, :string, default: nil
  prop scope, :any, required: true

  def update(assigns, socket) do
    socket = assign(socket, assigns)

    scoped =
      Bonfire.Common.Settings.LiveHandler.scoped(
        socket.assigns.scope,
        socket.assigns[:__context__]
      )

    {:ok,
     assign(socket,
       extra_locales:
         socket.assigns.extra_locales ||
           Settings.get([Bonfire.Common.Localise, :extra_locales], [], context: scoped),
       primary_locale:
         socket.assigns.primary_locale ||
           Settings.get([Bonfire.Common.Localise.Cldr, :default_locale], "en", context: scoped)
     )}
  end

  # replaced by "move_extra_locale" below, which `MoveButtonsLive` sends with a direction
  # def handle_event("move_extra_locale_up", %{"index" => idx}, socket) do
  #   idx = String.to_integer(idx)
  #   extra_locales = socket.assigns.extra_locales
  #   new_locales = move_item(extra_locales, idx, idx - 1)
  #   save_and_update(socket, new_locales)
  # end
  #
  # def handle_event("move_extra_locale_down", %{"index" => idx}, socket) do
  #   idx = String.to_integer(idx)
  #   extra_locales = socket.assigns.extra_locales
  #   new_locales = move_item(extra_locales, idx, idx + 1)
  #   save_and_update(socket, new_locales)
  # end

  def handle_event("move_extra_locale", %{"index" => idx, "direction" => direction}, socket) do
    idx = String.to_integer(idx)
    to = if direction == "up", do: idx - 1, else: idx + 1
    save_and_update(socket, move_item(socket.assigns.extra_locales, idx, to))
  end

  def handle_event("remove_extra_locale", %{"index" => idx}, socket) do
    idx = String.to_integer(idx)
    extra_locales = List.delete_at(socket.assigns.extra_locales, idx)
    save_and_update(socket, extra_locales)
  end

  def handle_event("add_extra_locale", %{"new_locale" => locale} = _params, socket) do
    if locale == "" do
      {:noreply, socket}
    else
      extra_locales =
        socket.assigns.extra_locales
        |> Enum.concat([locale])
        |> Enum.uniq()
        |> Enum.reject(&(&1 == socket.assigns.primary_locale))

      save_and_update(socket, extra_locales)
    end
  end

  defp save_and_update(socket, new_locales) do
    Settings.put([Bonfire.Common.Localise, :extra_locales], new_locales,
      scope: e(assigns(socket), :scope, nil),
      current_user: current_user(socket)
    )

    {:noreply, assign(socket, extra_locales: new_locales)}
  end

  @doc """
  Moves an item in a list from one index to another.
  ## Examples
      iex> move_item(["a", "b", "c"], 2, 0)
      ["c", "a", "b"]
  """
  def move_item(list, from, to)
      when from != to and from in 0..(length(list) - 1)//1 and to in 0..(length(list) - 1)//1 do
    item = Enum.at(list, from)

    list
    |> List.delete_at(from)
    |> List.insert_at(to, item)
  end

  def move_item(list, _, _), do: list
end
