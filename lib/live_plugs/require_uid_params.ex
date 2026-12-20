defmodule Bonfire.UI.Common.LivePlugs.RequireUidParams do
  @moduledoc """
  Answers 404 for a request whose path params are not IDs, before the view loads anything: no query, boundary check or render.

  Use it with the names of the params to check, before the other `on_mount` hooks, eg. `on_mount {Bonfire.UI.Common.LivePlugs.RequireUidParams, ["id"]}`. A param that is absent is not checked, and a `.md` suffix (the markdown version of a page) is ignored. Note it only applies to views whose path params are all expected to be IDs, not usernames or other names.
  """
  use Bonfire.Common.Utils

  def on_mount(keys, params, _session, socket) when is_map(params) do
    if Enum.all?(List.wrap(keys), &uid_or_absent?(params[&1])) do
      {:cont, socket}
    else
      raise Bonfire.Fail, :not_found
    end
  end

  def on_mount(_keys, _params, _session, socket), do: {:cont, socket}

  defp uid_or_absent?(nil), do: true

  defp uid_or_absent?(value) when is_binary(value),
    do: value |> String.replace_suffix(".md", "") |> Types.is_uid?()

  defp uid_or_absent?(_), do: false
end
