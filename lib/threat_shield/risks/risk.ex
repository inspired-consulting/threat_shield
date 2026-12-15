defmodule ThreatShield.Risks.Risk do
  use Ecto.Schema
  use Gettext, backend: ThreatShieldWeb.Gettext
  import Ecto.Changeset

  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Keys
  alias ThreatShield.Risks.RiskScale
  alias ThreatShield.Threats.Threat
  alias ThreatShield.Mitigations.Mitigation

  @moduledoc """
  A risk is a possible damage that a threat can cause. It is rated with the likelihood and the
  impact on the scale of the organisation, see `ThreatShield.Risks.RiskScale`, once as it is
  now and once as it should be after the treatment (target).

  The cost estimate (cost per event and events per year) is optional and does not change the
  risk level.
  """

  @statuses [:identified, :assessed, :in_treatment, :closed]
  @treatments [:reduce, :avoid, :share, :accept]
  @levels 1..5

  schema "risks" do
    field :key, :string
    field :name, :string
    field :description, :string

    field :likelihood, :integer
    field :impact, :integer
    field :target_likelihood, :integer
    field :target_impact, :integer
    field :rating_reason, :string
    field :treatment, Ecto.Enum, values: @treatments
    field :status, Ecto.Enum, values: @statuses, default: :identified

    field :cost_per_event, :integer
    field :events_per_year, :float

    # Set by `ThreatShield.Owner`
    belongs_to :owner_member, ThreatShield.Accounts.Membership
    field :owner_text, :string
    field :last_review, :date
    field :next_review, :date

    belongs_to :organisation, Organisation
    belongs_to :threat, Threat

    many_to_many :mitigations, Mitigation, join_through: "mitigation_risks"

    timestamps()
  end

  @ratings ~w(likelihood impact target_likelihood target_impact)a
  @fields ~w(key name description rating_reason treatment status cost_per_event
             events_per_year owner_text last_review next_review)a ++ @ratings

  @doc false
  def changeset(risk, attrs) do
    changeset =
      risk
      |> cast(attrs, @fields)
      |> Keys.validate()
      |> validate_required([:name, :description, :status])
      |> validate_length(:name, max: 60)
      |> validate_length(:description, max: 4000)
      |> validate_length(:rating_reason, max: 2000)
      |> validate_length(:owner_text, max: 100)
      |> validate_number(:events_per_year, greater_than_or_equal_to: 0)
      |> validate_number(:cost_per_event,
        greater_than_or_equal_to: 0,
        less_than_or_equal_to: 2_147_483_647
      )

    Enum.reduce(@ratings, changeset, &validate_inclusion(&2, &1, @levels))
  end

  def statuses(), do: @statuses
  def treatments(), do: @treatments

  def treatment_label(:reduce), do: dgettext("risks", "reduce")
  def treatment_label(:avoid), do: dgettext("risks", "avoid")
  def treatment_label(:share), do: dgettext("risks", "share")
  def treatment_label(:accept), do: dgettext("risks", "accept")
  def treatment_label(_none), do: nil

  @doc """
  The score of the current rating, or of the target rating with `:target`.
  """
  def score(%__MODULE__{} = risk), do: RiskScale.score(risk.likelihood, risk.impact)

  def score(%__MODULE__{} = risk, :target),
    do: RiskScale.score(risk.target_likelihood, risk.target_impact)

  @doc """
  The risk level of the current or the target rating on the scale.
  """
  def level(%__MODULE__{} = risk, %RiskScale{} = scale),
    do: RiskScale.risk_level(scale, score(risk))

  def level(%__MODULE__{} = risk, %RiskScale{} = scale, :target),
    do: RiskScale.risk_level(scale, score(risk, :target))

  @doc """
  The expected cost per year, or `nil` if a value is missing.
  """
  def cost_per_year(%{cost_per_event: cost, events_per_year: events})
      when is_number(cost) and is_number(events),
      do: round(cost * events)

  def cost_per_year(_risk), do: nil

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

  def with_owner(query), do: preload(query, ^ThreatShield.Owner.preload())

  def where_organisation(query, org_id) do
    where(query, [organisation: o], o.id == ^org_id)
  end

  def preload_threat(query) do
    query
    |> preload([threat: t], threat: {t, [:components, :assets]})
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
