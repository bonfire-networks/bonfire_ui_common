# was `Bonfire.UI.Social.Activity.TruncatableContentLive`: generic once it no longer read the activity or object
defmodule Bonfire.UI.Common.TruncatableContentLive do
  use Bonfire.UI.Common.Web, :stateless_component

  prop html_body, :string, required: true
  # prop activity, :any, default: nil
  # prop object, :any, required: true
  # the DOM ids are built from `parent_id` alone, which the caller derives from its activity's component id (so it already names the object): the activity and object were only read for their ids
  prop parent_id, :any, required: true
  prop showing_within, :atom, default: nil
  prop viewing_main_object, :boolean, default: false
  prop activity_inception, :boolean, default: false
  prop object_type, :atom, default: nil

  # media the body places where it sits, by the URL the body has for it (see `Bonfire.Files.InlineMedia`)
  prop inline_media, :map, default: %{}

  # the body already cut at that media (see `Bonfire.Files.InlineMedia.split/3`), so it isn't cut again
  prop body_parts, :any, default: nil
  # a sensitive post: its inline media are covered, as in the attachment list
  prop cw, :any, default: nil

  # unless a content warning's own Show opens the whole body (see `Bonfire.UI.Social.Activity.MediaLive`)
  prop behind_warning, :boolean, default: false
end
