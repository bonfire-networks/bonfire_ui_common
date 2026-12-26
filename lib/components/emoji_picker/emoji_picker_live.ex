defmodule Bonfire.UI.Common.EmojiPickerLive do
  @moduledoc """
  The emoji button and its picker: a floating panel, or below `lg` a bottom sheet, which closes once an emoji is picked.

  A picked emoji (or a custom emoji's shortcode) is sent as a `bonfire:insert_at_cursor` DOM event, which the composer's editor and plain fields already take. The picker's script and its emoji list load the first time it opens, the user's custom emojis every time, all from this server.
  """
  use Bonfire.UI.Common.Web, :stateless_component

  # the languages there is an emoji list for, which the build copies (`assets/copy_emoji_lists.mjs`)
  @languages_file Path.join(__DIR__, "../../../assets/emoji_languages.json")
  @external_resource @languages_file
  @languages @languages_file |> File.read!() |> Jason.decode!()

  @doc "Unique DOM id, also used for the trigger's, the panel's and the picker's."
  prop id, :string, required: true

  @doc "What answers `SmartInput:custom_emojis`."
  prop event_target, :any, default: nil

  @doc """
  The emoji list to use for a page's language, English when there is none.

      iex> list_language("it")
      "it"
      iex> list_language("fr-CA")
      "fr"
      iex> list_language("es-MX")
      "es-mx"
      iex> list_language("zh-TW")
      "zh-hant"
      iex> list_language("ca")
      "en"
  """
  def list_language(page_language) do
    language = String.downcase(page_language)
    base = language |> String.split("-") |> List.first()

    cond do
      language in ["zh-tw", "zh-hk", "yue"] -> "zh-hant"
      language in @languages -> language
      base in @languages -> base
      true -> "en"
    end
  end
end
