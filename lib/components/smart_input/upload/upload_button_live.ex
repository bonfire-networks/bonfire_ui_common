defmodule Bonfire.UI.Common.UploadButtonLive do
  use Bonfire.UI.Common.Web, :stateless_component

  @doc "The composer's uploads; the button stops at `uploads.files.max_entries` (given to `allow_upload/3` in `Bonfire.UI.Common.SmartInputContainerLive`), so it can't disagree with what the upload accepts."
  prop uploads, :any, default: nil
  prop uploaded_files, :list, default: []

  # defp upload_error_to_string(:too_large), do: "The file is too large"
end
