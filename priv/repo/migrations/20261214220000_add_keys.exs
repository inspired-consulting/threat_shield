defmodule ThreatShield.Repo.Migrations.AddKeys do
  use Ecto.Migration

  def up do
    for table <- [:risks, :mitigations] do
      alter table(table) do
        add :organisation_id, references(:organisations, on_delete: :delete_all)
      end
    end

    execute """
    UPDATE risks SET organisation_id = threats.organisation_id
    FROM threats WHERE threats.id = risks.threat_id
    """

    execute """
    UPDATE mitigations SET organisation_id = risks.organisation_id
    FROM risks WHERE risks.id = mitigations.risk_id
    """

    for table <- [:risks, :mitigations] do
      execute "ALTER TABLE #{table} ALTER COLUMN organisation_id SET NOT NULL"
    end

    for table <- [:components, :assets, :threats, :risks, :mitigations] do
      alter table(table) do
        add :key, :string, size: 20
      end

      create unique_index(table, [:organisation_id, :key])
    end

    create table(:key_counters, primary_key: false) do
      add :organisation_id, references(:organisations, on_delete: :delete_all), primary_key: true
      add :kind, :string, primary_key: true
      add :last_number, :bigint, null: false
    end
  end

  def down do
    drop table(:key_counters)

    for table <- [:components, :assets, :threats, :risks, :mitigations] do
      drop unique_index(table, [:organisation_id, :key])

      alter table(table) do
        remove :key
      end
    end

    for table <- [:risks, :mitigations] do
      alter table(table) do
        remove :organisation_id
      end
    end
  end
end
