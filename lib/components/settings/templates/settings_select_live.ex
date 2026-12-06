defmodule Bonfire.UI.Common.SettingsSelectLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop keys, :any, default: []
  prop options, :any, default: []
  prop default_value, :any, default: nil

  prop scope, :any, default: nil
  prop id, :string, default: nil
  prop name, :string, default: nil
  prop description, :string, default: nil
  prop label, :string, default: nil
  prop label_name, :string, default: nil

  @doc "Places the control beneath its description for settings displayed in a panel grid."
  prop stacked, :boolean, default: false

  prop current_value, :any, default: :load_from_settings
  prop input, :string, default: nil

  @doc "Show the chosen option's label without the select, for a viewer who may see the setting but not change it (as `Bonfire.UI.Common.Settings.NumberLive` shows its value)."
  prop read_only, :boolean, default: false

  def render(assigns) do
    assigns
    |> Bonfire.Common.Settings.LiveHandler.maybe_assign_input_value_from_keys()
    # a select has no placeholder to show an inherited value in, so with none of its own it shows that one as chosen, rather than its first option
    |> then(fn assigns ->
      if is_nil(assigns[:current_value]),
        do: Map.put(assigns, :current_value, assigns[:inherited_value]),
        else: assigns
    end)
    |> render_sface()
  end

  @doc """
  The label of the option matching `current_value`, compared as text as the select marks it `selected`. When none matches, the value itself, so a stored value outside the options still shows as it is; or, for no value, the first option's label, which is what the select shows with nothing `selected`.

      iex> selected_label([{nil, "Chronological"}, {:latest_reply, "By latest reply"}], :latest_reply)
      "By latest reply"

      iex> selected_label([{nil, "Chronological"}, {:latest_reply, "By latest reply"}], nil)
      "Chronological"

      iex> selected_label(["flat", "nested"], :flat)
      "flat"

      iex> selected_label([{3, "3 levels"}], 5)
      "5"

      iex> selected_label([{3, "3 levels"}, {4, "4 levels"}], nil)
      "3 levels"
  """
  def selected_label(options, current_value) do
    options = options || []

    Enum.find_value(options, &option_label(&1, current_value)) ||
      if(to_string(current_value) == "", do: options |> Enum.at(0) |> label_of()) ||
      to_string(current_value)
  end

  defp option_label({key, label}, value), do: if(to_string(key) == to_string(value), do: label)

  defp option_label(option, value),
    do: if(to_string(option) == to_string(value), do: to_string(option))

  defp label_of({_key, label}), do: label
  defp label_of(nil), do: nil
  defp label_of(option), do: to_string(option)
end
