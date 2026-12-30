defmodule Bonfire.UI.Common.InlineComposerPlaceholderLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop prompt, :any, default: nil
  prop selected_tab, :any, default: nil

  prop smart_input_opts, :any, default: nil

  @doc "Draw the bottom rule, with full card padding; off when the caller wraps the composer in a section that draws its own, which also tightens the padding above and below."
  prop divider, :boolean, default: true

  @hidden_tabs ~w(settings members followers mentions submitted)

  def show?(selected_tab),
    do: to_string(selected_tab || "") not in @hidden_tabs
end
