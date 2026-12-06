defmodule Bonfire.UI.Common.SettingsSelectLiveTest do
  @moduledoc "The label a read-only settings select shows for its value (`selected_label/2`)."
  use ExUnit.Case, async: true

  doctest Bonfire.UI.Common.SettingsSelectLive, only: [selected_label: 2], import: true
end
