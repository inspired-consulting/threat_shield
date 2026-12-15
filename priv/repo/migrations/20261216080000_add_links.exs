defmodule ThreatShield.Repo.Migrations.AddLinks do
  use Ecto.Migration

  # {table, column of the entity, referenced table, column of the link}
  @links [
    {:threat_components, :threat_id, :threats, :component_id, :components},
    {:threat_assets, :threat_id, :threats, :asset_id, :assets},
    {:asset_components, :asset_id, :assets, :component_id, :components}
  ]

  def up do
    # Deleting either side deletes only the link, see ADR 0005.
    for {table, from, from_table, to, to_table} <- @links do
      create table(table, primary_key: false) do
        add from, references(from_table, on_delete: :delete_all), primary_key: true
        add to, references(to_table, on_delete: :delete_all), primary_key: true
      end

      create index(table, [to])

      execute """
      INSERT INTO #{table} (#{from}, #{to})
      SELECT id, #{to} FROM #{from_table} WHERE #{to} IS NOT NULL
      """
    end

    alter table(:threats) do
      remove :component_id
      remove :asset_id
    end

    alter table(:assets) do
      remove :component_id
    end
  end

  # Keeps one link of each kind, the one with the lowest id.
  def down do
    alter table(:threats) do
      add :component_id, references(:components, on_delete: :delete_all)
      add :asset_id, references(:assets, on_delete: :nilify_all)
    end

    alter table(:assets) do
      add :component_id, references(:components, on_delete: :delete_all)
    end

    create index(:threats, [:component_id])
    create index(:threats, [:asset_id])
    create index(:assets, [:component_id])

    for {table, from, from_table, to, _to_table} <- @links do
      execute """
      UPDATE #{from_table} SET #{to} = l.#{to}
      FROM (SELECT #{from}, min(#{to}) AS #{to} FROM #{table} GROUP BY #{from}) l
      WHERE l.#{from} = #{from_table}.id
      """

      drop table(table)
    end
  end
end
