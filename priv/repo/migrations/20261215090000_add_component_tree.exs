defmodule ThreatShield.Repo.Migrations.AddComponentTree do
  use Ecto.Migration

  def change do
    alter table(:components) do
      # Deleting a component deletes its parts, as it deletes its assets and threats.
      add :parent_id, references(:components, on_delete: :delete_all)
      add :kind, :string, null: false, default: "software"
      add :stereotype, :string
    end

    create index(:components, [:parent_id])

    # A name is unique below the same parent. Systems have no parent, and NULL counts as one
    # value here.
    drop unique_index(:components, [:organisation_id, :name])

    create unique_index(:components, [:organisation_id, :parent_id, :name], nulls_distinct: false)
  end
end
