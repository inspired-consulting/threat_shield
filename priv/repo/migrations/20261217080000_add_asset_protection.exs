defmodule ThreatShield.Repo.Migrations.AddAssetProtection do
  use Ecto.Migration

  @criticality ~w(criticality_loss criticality_theft criticality_publication criticality_overall)a

  def up do
    alter table(:assets) do
      add :confidentiality, :smallint
      add :integrity, :smallint
      add :availability, :smallint
      add :classification, :string
      # The owner is a member of the organisation or a text, see ADR 0006.
      add :owner_member_id, references(:memberships, on_delete: :nilify_all)
      add :owner_text, :string
      add :last_review, :date
      add :next_review, :date
    end

    create index(:assets, [:owner_member_id])

    # The old values went from 0 to 5, and 0 meant "not rated". Theft and publication are both
    # about confidentiality, loss is about availability.
    execute """
    UPDATE assets SET
      confidentiality = NULLIF(LEAST(5, ROUND(GREATEST(criticality_theft, criticality_publication, 0))), 0),
      availability = NULLIF(LEAST(5, ROUND(GREATEST(criticality_loss, 0))), 0)
    """

    alter table(:assets) do
      for column <- @criticality, do: remove(column)
    end
  end

  def down do
    alter table(:assets) do
      for column <- @criticality, do: add(column, :float)
    end

    flush()

    execute """
    UPDATE assets SET
      criticality_loss = COALESCE(availability, 0),
      criticality_theft = COALESCE(confidentiality, 0),
      criticality_publication = COALESCE(confidentiality, 0),
      criticality_overall = COALESCE(GREATEST(confidentiality, integrity, availability), 0)
    """

    drop index(:assets, [:owner_member_id])

    alter table(:assets) do
      remove :confidentiality
      remove :integrity
      remove :availability
      remove :classification
      remove :owner_member_id
      remove :owner_text
      remove :last_review
      remove :next_review
    end
  end
end
