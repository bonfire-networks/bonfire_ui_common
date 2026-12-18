defmodule Bonfire.UI.Common.Repo.Migrations.DeleteRemoteOgCards do
  use Ecto.Migration

  @disable_ddl_transaction true

  # deletes the link-preview cards made for remote posts before cards were limited to local posts: walks the card files, inline, so the migration waits until they are all checked. Safe to re-run
  def up do
    # the migration's own repo, so the lookup reads the database being migrated
    Bonfire.UI.Common.SEOImage.delete_remote_cards(repo: repo())
  end

  def down, do: :ok
end
