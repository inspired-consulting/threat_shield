defmodule ThreatShield.Repo.Migrations.LinkMitigationsToRisks do
  use Ecto.Migration

  def up do
    # Deleting either side deletes only the link, see ADR 0005.
    create table(:mitigation_risks, primary_key: false) do
      add :mitigation_id, references(:mitigations, on_delete: :delete_all), primary_key: true
      add :risk_id, references(:risks, on_delete: :delete_all), primary_key: true
    end

    create index(:mitigation_risks, [:risk_id])

    execute "INSERT INTO mitigation_risks (mitigation_id, risk_id) SELECT id, risk_id FROM mitigations"

    alter table(:mitigations) do
      remove :risk_id
      # The status says the same: implemented or verified.
      remove :is_implemented
      add :due_date, :date
      # The owner is a member of the organisation or a text, see ADR 0006.
      add :owner_member_id, references(:memberships, on_delete: :nilify_all)
      add :owner_text, :string
    end

    create index(:mitigations, [:owner_member_id])
  end

  def down do
    alter table(:mitigations) do
      add :risk_id, references(:risks, on_delete: :delete_all)
      add :is_implemented, :boolean, default: false, null: false
    end

    flush()

    execute """
    UPDATE mitigations SET
      risk_id = (SELECT MIN(risk_id) FROM mitigation_risks WHERE mitigation_id = mitigations.id),
      is_implemented = status IN ('implemented', 'verified')
    """

    # The old model has no mitigations without a risk.
    execute "DELETE FROM mitigations WHERE risk_id IS NULL"
    execute "ALTER TABLE mitigations ALTER COLUMN risk_id SET NOT NULL"

    create index(:mitigations, [:risk_id])
    drop index(:mitigations, [:owner_member_id])

    alter table(:mitigations) do
      remove :due_date
      remove :owner_member_id
      remove :owner_text
    end

    drop table(:mitigation_risks)
  end
end
