defmodule ThreatShield.Mitigations.Mitigation do
  @moduledoc """
  A measure that reduces risks. It belongs to the organisation and can reduce several risks,
  see ADR 0005.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Keys
  alias ThreatShield.Risks.Risk

  @statuses [:open, :in_progress, :implemented, :verified, :failed, :deferred, :obsolete]

  schema "mitigations" do
    field :key, :string
    field :name, :string
    field :description, :string
    field :issue_link, :string

    field :status, Ecto.Enum, values: @statuses, default: :open
    field :due_date, :date

    field :implementation_date, :date
    field :implementation_notes, :string

    field :verification_date, :date
    field :verification_method, :string
    field :verification_result, :string

    # Set by `ThreatShield.Owner`
    belongs_to :owner_member, ThreatShield.Accounts.Membership
    field :owner_text, :string

    belongs_to :organisation, Organisation
    # Set by `ThreatShield.Mitigations`, see `ThreatShield.Links`.
    many_to_many :risks, Risk, join_through: "mitigation_risks", on_replace: :delete

    timestamps()
  end

  @fields ~w(key name description issue_link status due_date implementation_notes
             implementation_date verification_date verification_method verification_result
             owner_text)a

  @doc false
  def changeset(mitigation, attrs) do
    mitigation
    |> cast(attrs, @fields)
    |> Keys.validate()
    |> validate_required([:name, :description, :status])
    |> validate_length(:name, max: 60)
    |> validate_length(:description, max: 4000)
    |> validate_length(:implementation_notes, max: 255)
    |> validate_length(:verification_method, max: 255)
    |> validate_length(:verification_result, max: 255)
    |> validate_length(:issue_link, max: 255)
    |> validate_length(:owner_text, max: 100)
  end

  def statuses(), do: @statuses

  @doc """
  True if the status says that the mitigation is implemented.
  """
  def implemented?(%__MODULE__{status: status}), do: status in [:implemented, :verified]

  @doc """
  True if the due date is before `today` and the mitigation is still to be done.
  """
  def overdue?(%__MODULE__{due_date: %Date{} = due, status: status}, %Date{} = today),
    do: status in [:open, :in_progress, :failed] and Date.before?(due, today)

  def overdue?(_mitigation, _today), do: false

  import Ecto.Query

  def get(id) do
    from(e in __MODULE__, as: :mitigation, where: e.id == ^id)
  end

  def from() do
    from(e in __MODULE__, as: :mitigation)
  end

  def for_user(query, user_id) do
    query
    |> join(:inner, [mitigation: m], assoc(m, :organisation), as: :organisation)
    |> Organisation.for_user(user_id)
  end

  def for_user(query, user_id, right) do
    query
    |> join(:inner, [mitigation: m], assoc(m, :organisation), as: :organisation)
    |> Organisation.for_user(user_id, right)
  end

  def where_organisation(query, org_id) do
    where(query, [mitigation: m], m.organisation_id == ^org_id)
  end

  @doc """
  Only mitigations that are linked to one of the risks.
  """
  def where_risk(query, risk_ids) when is_list(risk_ids) do
    linked = from(l in "mitigation_risks", where: l.risk_id in ^risk_ids, select: l.mitigation_id)
    where(query, [mitigation: m], m.id in subquery(linked))
  end

  def where_risk(query, risk_id), do: where_risk(query, [risk_id])

  @doc """
  Preloads the risks with their threats, and the owner.
  """
  def with_links(query),
    do: preload(query, risks: :threat, owner_member: :user)

  def preload_organisation(query) do
    preload(query, [organisation: o], organisation: o)
  end

  def preload_membership(query) do
    preload(query, [organisation: o], organisation: {o, memberships: :user})
  end

  def select(query) do
    select(query, [mitigation: m], m)
  end
end
