defmodule Bonfire.UI.Common.ChangeThemeLive do
  @moduledoc "Chooses which of several themes a mode (light or dark) uses, each shown as a chip in its own colours."
  use Bonfire.UI.Common.Web, :stateless_component

  prop id, :string, required: true
  prop label, :string, required: true
  prop key, :string, default: "instance_theme"
  prop theme, :string
  prop themes, :any, default: []

  prop scope, :any, default: nil
end
