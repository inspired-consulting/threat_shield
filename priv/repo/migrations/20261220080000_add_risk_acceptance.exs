defmodule ThreatShield.Repo.Migrations.AddRiskAcceptance do
  @moduledoc """
  A formal acceptance of a risk: who accepted it, when, why, and until when.

  Risks that are closed with the treatment "accept" have no acceptance yet, so they are
  reopened: their status becomes "assessed". The rollback keeps this status.
  """
  use Ecto.Migration

  def up do
    alter table(:risks) do
      add :accepted_by_member_id, references(:memberships, on_delete: :nilify_all)
      add :accepted_by, :string
      add :accepted_at, :utc_datetime
      add :acceptance_reason, :text
      add :accepted_until, :date
    end

    create index(:risks, [:accepted_by_member_id])

    execute "UPDATE risks SET status = 'assessed' WHERE status = 'closed' AND treatment = 'accept'"
  end

  # The reopened risks stay open: the rollback cannot tell them from others.
  def down do
    drop index(:risks, [:accepted_by_member_id])

    alter table(:risks) do
      remove :accepted_by_member_id
      remove :accepted_by
      remove :accepted_at
      remove :acceptance_reason
      remove :accepted_until
    end
  end
end
