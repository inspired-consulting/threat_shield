defmodule ThreatShield.Assets.Asset do
  use Ecto.Schema
  import Ecto.Changeset

  alias ThreatShield.Systems.System
  alias ThreatShield.Accounts.Organisation

  schema "assets" do
    field :name, :string
    field :description, :string
    field :criticality_loss, :float
    field :criticality_theft, :float
    field :criticality_publication, :float
    field :criticality_overall, :float

    has_many :threats, ThreatShield.Threats.Threat
    belongs_to :system, System
    belongs_to :organisation, Organisation
    timestamps()
  end

  @fields ~w(name description system_id criticality_loss criticality_theft criticality_publication criticality_overall)a

  @doc false
  def changeset(asset, attrs) do
    asset
    |> cast(attrs, @fields)
    |> validate_required([:name, :description, :organisation])
    |> validate_length(:name, max: 60)
    |> validate_length(:description, max: 4000)
    |> validate_number(:criticality_loss, greater_than_or_equal_to: 0, less_than_or_equal_to: 5)
    |> validate_number(:criticality_theft, greater_than_or_equal_to: 0, less_than_or_equal_to: 5)
    |> validate_number(:criticality_publication,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 5
    )
    |> validate_number(:criticality_overall,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 5
    )
  end

  @doc """
  The overall criticality is at least the average of the three single values. The user
  can set a higher value.
  """
  def calc_overall_criticality(%__MODULE__{
        criticality_loss: loss,
        criticality_theft: theft,
        criticality_publication: publication,
        criticality_overall: overall
      }) do
    if not is_nil(loss) and not is_nil(theft) and not is_nil(publication) do
      calc = (loss + theft + publication) / 3
      max(calc, overall || 0.0)
    else
      overall
    end
  end

  import Ecto.Query

  def from() do
    from(e in __MODULE__, as: :asset)
  end

  def get(id) do
    from(e in __MODULE__, as: :asset, where: e.id == ^id)
  end

  def for_organisation(query, org_id) do
    where(query, organisation_id: ^org_id)
  end

  def for_user(query, user_id) do
    join(query, :inner, [asset: t], assoc(t, :organisation), as: :organisation)
    |> Organisation.for_user(user_id)
  end

  def for_user(query, user_id, right) do
    join(query, :inner, [asset: t], assoc(t, :organisation), as: :organisation)
    |> Organisation.for_user(user_id, right)
  end

  def where_system(query, system_id) do
    where(query, system_id: ^system_id)
  end

  def preload_organisation(query) do
    query
    |> preload([organisation: o], organisation: o)
  end

  def preload_membership(query) do
    query
    |> preload([organisation: o, memberships: m], organisation: {o, :memberships})
  end

  def with_org_systems(query) do
    query
    |> join(:left, [organisation: o], assoc(o, :systems), as: :org_systems)
    |> preload([organisation: o, org_systems: s], organisation: {o, systems: s})
  end

  def with_org_assets(query) do
    query
    |> join(:left, [organisation: o], assoc(o, :assets), as: :assets)
    |> preload([organisation: o, assets: a], organisation: {o, assets: a})
  end

  def with_system(query) do
    query
    |> join(:left, [asset: a], assoc(a, :system), as: :system)
    |> preload([system: s], system: s)
  end

  def with_threats(query) do
    query
    |> join(:left, [asset: a], assoc(a, :threats), as: :threats)
    |> preload([threats: t], threats: t)
  end

  def select(query) do
    query
    |> select([asset: a], a)
  end
end
