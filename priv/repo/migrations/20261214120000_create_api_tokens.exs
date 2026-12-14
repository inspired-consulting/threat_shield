defmodule ThreatShield.Repo.Migrations.CreateApiTokens do
  use Ecto.Migration

  def change do
    create table(:api_tokens) do
      add :name, :string, null: false
      add :token_hash, :binary, null: false
      add :read_only, :boolean, null: false, default: true
      add :expires_at, :utc_datetime, null: false
      add :last_used_at, :utc_datetime
      # A token belongs to a membership, so it is deleted when the user leaves the organisation.
      add :membership_id, references(:memberships, on_delete: :delete_all), null: false

      timestamps(updated_at: false, type: :utc_datetime)
    end

    create unique_index(:api_tokens, [:token_hash])
    create index(:api_tokens, [:membership_id])
  end
end
