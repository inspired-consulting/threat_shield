defmodule ThreatShield.Assets.Asset do
  use Ecto.Schema
  import Ecto.Changeset

  alias ThreatShield.Components.Component
  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Keys

  schema "assets" do
    field :key, :string
    field :name, :string
    field :description, :string
    field :criticality_loss, :float
    field :criticality_theft, :float
    field :criticality_publication, :float
    field :criticality_overall, :float

    many_to_many :threats, ThreatShield.Threats.Threat, join_through: "threat_assets"
    # Set by `ThreatShield.Assets`, see `ThreatShield.Links`.
    many_to_many :components, Component, join_through: "asset_components", on_replace: :delete

    # Why an asset is in the list of a component: `{:component, c}`. See
    # `ThreatShield.Assets.list_for_component/2`.
    field :origins, :any, virtual: true
    belongs_to :organisation, Organisation
    timestamps()
  end

  @fields ~w(key name description criticality_loss criticality_theft criticality_publication criticality_overall)a

  @doc false
  def changeset(asset, attrs) do
    asset
    |> cast(attrs, @fields)
    |> Keys.validate()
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

  @doc """
  Only assets that are linked to one of the components.
  """
  def where_component(query, component_ids) when is_list(component_ids) do
    linked =
      from(l in "asset_components", where: l.component_id in ^component_ids, select: l.asset_id)

    where(query, [asset: a], a.id in subquery(linked))
  end

  def where_component(query, component_id), do: where_component(query, [component_id])

  def with_links(query), do: preload(query, :components)

  def preload_organisation(query) do
    query
    |> preload([organisation: o], organisation: o)
  end

  def preload_membership(query) do
    query
    |> preload([organisation: o, memberships: m], organisation: {o, :memberships})
  end

  def with_org_components(query) do
    query
    |> join(:left, [organisation: o], assoc(o, :components), as: :org_components)
    |> preload([organisation: o, org_components: s], organisation: {o, components: s})
  end

  def with_org_assets(query) do
    query
    |> join(:left, [organisation: o], assoc(o, :assets), as: :assets)
    |> preload([organisation: o, assets: a], organisation: {o, assets: a})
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
