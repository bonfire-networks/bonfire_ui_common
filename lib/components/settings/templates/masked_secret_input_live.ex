defmodule Bonfire.UI.Common.MaskedSecretInputLive do
  @moduledoc """
  A masked field for a secret (an API key, a password): it shows whether a value is set and where it comes from, never the value itself.

  The input is a password field that never has a `value` attribute, so the secret cannot reach the page. An empty submit means "keep the current value": a form that uses this component must drop the field from what it saves when it is empty.

  The remove button sends `remove_event` (with `remove_target` and the `remove_values` as `phx-value-*`), like the other settings templates.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  prop name, :string, required: true
  prop id, :string, default: nil
  prop label, :string, default: nil

  @doc "Show the label; off where the row around the field names it already, and the label then only reaches screen readers."
  prop show_label, :boolean, default: true

  prop description, :string, default: nil
  prop placeholder, :string, default: nil
  prop required, :boolean, default: false
  prop disabled, :boolean, default: false

  @doc "Whether a value is stored. Only this is shown, never the value."
  prop set?, :boolean, default: false

  @doc "Where the value comes from, as `Bonfire.Common.Secret.source/1` gives it: `:user`, `:instance`, `:config`, or `{:default_from_env, \"VAR_NAME\"}` for the server's environment. Compared with the page's own `scope`."
  prop source, :any, default: nil

  @doc "The layer this page sets (`:user`, `:account` or `:instance`). A value from this layer (or a more specific one) is plain \"Set\"; one from a layer below it says where it comes from, with the hint that a value entered here is used instead."
  prop scope, :atom, default: :user

  # most specific first: the order the layers overwrite each other in (see `Bonfire.Common.Settings`)
  defp rank(:user), do: 0
  defp rank(:account), do: 1
  defp rank(:instance), do: 2
  defp rank(:config), do: 3
  defp rank({:default_from_env, _var}), do: 3
  defp rank(_), do: nil

  @doc "Whether the source is a layer below the page's own scope: the value is overridden by one entered here."
  def below_scope?(source, scope) do
    with source_rank when not is_nil(source_rank) <- rank(source),
         scope_rank when not is_nil(scope_rank) <- rank(scope) do
      source_rank > scope_rank
    else
      _ -> false
    end
  end

  @doc "The event the remove button sends. No button without it."
  prop remove_event, :string, default: nil
  prop remove_target, :any, default: nil

  @doc "Extra `phx-value-*` attributes for the remove button, eg. `%{\"phx-value-keys\" => \"mail:key\"}`."
  prop remove_values, :map, default: %{}

  def render(assigns) do
    assigns
    |> assign(
      :input_id,
      assigns[:id] || "secret_" <> String.replace("#{assigns.name}", ~r/[^A-Za-z0-9]+/, "_")
    )
    |> assign(:overrides?, below_scope?(assigns[:source], assigns[:scope]))
    |> render_sface()
  end

  def status_text(false, _source, _scope), do: l("Not set")

  def status_text(true, source, scope) do
    if below_scope?(source, scope), do: below_text(source), else: l("Set")
  end

  defp below_text({:default_from_env, var}) when is_binary(var),
    do: l("Set by the server (%{var})", var: var)

  defp below_text({:default_from_env, nil}), do: l("Set by the server")
  defp below_text(:config), do: l("Set by the server")
  defp below_text(:instance), do: l("Set by the instance")
  defp below_text(_), do: l("Set")
end
