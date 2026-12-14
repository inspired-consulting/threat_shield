defmodule ThreatShield.Risks.Risk do
  use Ecto.Schema
  import Ecto.Changeset

  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Keys
  alias ThreatShield.Threats.Threat
  alias ThreatShield.Mitigations.Mitigation

  @moduledoc """
  A risk is a combination of a threat and an asset. It is the result of a risk assessment.
  0.0 - Insignificant: This label suggests that the risk has such a negligible impact that it can be considered as having no real effect or importance.
  1.0 - Very Low: Minimal impact and likelihood; may be easily mitigated or ignored.
  2.0 - Low: Slight impact; should be manageable with standard risk mitigation strategies.
  3.0 - Moderate: Noticeable impact; requires active management and monitoring.
  4.0 - High: Significant impact; high priority for mitigation and may require substantial resources.
  5.0 - Catastrophic/Extremely High: Critical impact; immediate and comprehensive action required, possibly involving major resource allocation or changes.
  """

  schema "risks" do
    field :key, :string
    field :name, :string
    field :description, :string
    field :estimated_cost, :integer
    field :probability, :float
    field :severity, :float

    field :status, Ecto.Enum,
      values: [
        :identified,
        :assessed,
        :mitigated,
        :accepted
      ],
      default: :identified

    belongs_to :organisation, Organisation
    belongs_to :threat, Threat

    has_many :mitigations, Mitigation

    timestamps()
  end

  @fields ~w(key name description estimated_cost probability severity status)a

  @doc false
  def changeset(risk, attrs) do
    risk
    |> cast(attrs, @fields)
    |> Keys.validate()
    |> validate_required([:name, :description])
    |> validate_length(:name, max: 60)
    |> validate_length(:description, max: 4000)
    |> validate_number(:severity, greater_than_or_equal_to: 0, less_than_or_equal_to: 5)
    |> validate_number(:probability, greater_than_or_equal_to: 0)
    |> validate_number(:estimated_cost,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 2_147_483_647
    )
  end

  def frequency_per_year(%{probability: probability}) do
    case probability do
      nil -> 0
      p -> p
    end
  end

  def severity(%{severity: severity}) do
    case severity do
      nil -> 0
      s -> s
    end
  end

  def estimated_risk_cost(%{estimated_cost: estimated_cost, probability: probability}),
    do: estimated_risk_cost(estimated_cost, probability)

  def estimated_risk_cost(estimated_cost, probability)
      when is_number(estimated_cost) and is_number(probability) do
    round(estimated_cost * probability)
  end

  def estimated_risk_cost(_estimated_cost, _probability), do: nil

  import Ecto.Query

  def get(id) do
    from(e in __MODULE__, as: :risk, where: e.id == ^id)
  end

  def all() do
    from(e in __MODULE__, as: :risk)
  end

  def for_user(query, user_id) do
    join(query, :inner, [risk: r], assoc(r, :threat), as: :threat)
    |> Threat.for_user(user_id)
  end

  def for_user(query, user_id, right) do
    join(query, :inner, [risk: r], assoc(r, :threat), as: :threat)
    |> Threat.for_user(user_id, right)
  end

  def where_organisation(query, org_id) do
    where(query, [organisation: o], o.id == ^org_id)
  end

  def preload_threat(query) do
    query
    |> preload([threat: t], threat: t)
    |> join(:left, [threat: t], assoc(t, :component), as: :threat_component)
    |> preload([threat: t, threat_component: s], threat: {t, component: s})
  end

  def preload_membership(query) do
    query
    |> preload([threat: t, organisation: o, memberships: m],
      threat: {t, organisation: {o, :memberships}}
    )
  end

  def with_mitigations(query) do
    query
    |> join(:left, [risk: r], assoc(r, :mitigations), as: :mitigations)
    |> preload([mitigations: m], mitigations: m)
  end

  def with_organisation(query) do
    query
    |> preload([threat: t, organisation: o], threat: {t, organisation: o})
  end

  def with_org_components(query) do
    query
    |> join(:left, [organisation: o], assoc(o, :components), as: :components)
    |> preload([threat: t, organisation: o, components: s],
      threat: {t, organisation: {o, components: s}}
    )
  end

  def select(query) do
    select(query, [risk: r], r)
  end
end
