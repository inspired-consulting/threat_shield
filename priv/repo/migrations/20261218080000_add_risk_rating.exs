defmodule ThreatShield.Repo.Migrations.AddRiskRating do
  use Ecto.Migration

  def up do
    # The scale of the organisation. Null means the default scale, see ThreatShield.Risks.RiskScale.
    alter table(:organisations) do
      add :risk_scale, :map
    end

    alter table(:risks) do
      add :likelihood, :smallint
      add :impact, :smallint
      add :target_likelihood, :smallint
      add :target_impact, :smallint
      add :treatment, :string
      add :rating_reason, :text
      # The owner is a member of the organisation or a text, see ADR 0006.
      add :owner_member_id, references(:memberships, on_delete: :nilify_all)
      add :owner_text, :string
      add :last_review, :date
      add :next_review, :date
    end

    create index(:risks, [:owner_member_id])

    rename table(:risks), :estimated_cost, to: :cost_per_event
    rename table(:risks), :probability, to: :events_per_year

    # The severity went from 0 to 5, and 0 meant "not rated".
    execute "UPDATE risks SET impact = NULLIF(LEAST(5, ROUND(GREATEST(severity, 0))), 0)"

    execute """
    UPDATE risks SET
      treatment = CASE status WHEN 'mitigated' THEN 'reduce' ELSE 'accept' END,
      status = 'closed'
    WHERE status IN ('mitigated', 'accepted')
    """

    alter table(:risks) do
      remove :severity
    end
  end

  def down do
    alter table(:risks) do
      add :severity, :float
    end

    flush()

    execute "UPDATE risks SET severity = impact"

    execute """
    UPDATE risks SET status = CASE
      WHEN status = 'closed' AND treatment = 'accept' THEN 'accepted'
      WHEN status = 'closed' THEN 'mitigated'
      WHEN status = 'in_treatment' THEN 'assessed'
      ELSE status END
    """

    rename table(:risks), :cost_per_event, to: :estimated_cost
    rename table(:risks), :events_per_year, to: :probability

    drop index(:risks, [:owner_member_id])

    alter table(:risks) do
      remove :likelihood
      remove :impact
      remove :target_likelihood
      remove :target_impact
      remove :treatment
      remove :rating_reason
      remove :owner_member_id
      remove :owner_text
      remove :last_review
      remove :next_review
    end

    alter table(:organisations) do
      remove :risk_scale
    end
  end
end
