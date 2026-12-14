defmodule ThreatShield.Repo.Migrations.RenameSystemsToComponents do
  use Ecto.Migration

  # See docs/adr/0004-components-instead-of-systems.md
  def change do
    rename table(:systems), to: table(:components)
    rename table(:assets), :system_id, to: :component_id
    rename table(:threats), :system_id, to: :component_id

    # Renaming a table or a column does not rename what belongs to it. Ecto expects these names,
    # for example to translate an error of the unique index.
    rename_relation("SEQUENCE", "systems_id_seq", "components_id_seq")
    rename_relation("INDEX", "systems_pkey", "components_pkey")

    rename_relation(
      "INDEX",
      "systems_organisation_id_name_index",
      "components_organisation_id_name_index"
    )

    rename_relation("INDEX", "assets_system_id_index", "assets_component_id_index")
    rename_relation("INDEX", "threats_system_id_index", "threats_component_id_index")

    rename_constraint(
      "components",
      "systems_organisation_id_fkey",
      "components_organisation_id_fkey"
    )

    rename_constraint("assets", "assets_system_id_fkey", "assets_component_id_fkey")
    rename_constraint("threats", "threats_system_id_fkey", "threats_component_id_fkey")
  end

  defp rename_relation(type, old, new) do
    execute "ALTER #{type} #{old} RENAME TO #{new}", "ALTER #{type} #{new} RENAME TO #{old}"
  end

  defp rename_constraint(table, old, new) do
    execute "ALTER TABLE #{table} RENAME CONSTRAINT #{old} TO #{new}",
            "ALTER TABLE #{table} RENAME CONSTRAINT #{new} TO #{old}"
  end
end
