defmodule Bonfire.UI.Common.ResetWidgetsLive do
  @moduledoc "\"Use instance defaults\": drops a person's own layout of the page, so the instance's applies again. In Customize's bar and under the settings' list."
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "Unique on the page."
  prop id, :string, required: true

  prop class, :css_class, default: nil
end
