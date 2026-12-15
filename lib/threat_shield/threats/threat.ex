defmodule ThreatShield.Threats.Threat do
  use Ecto.Schema
  import Ecto.Changeset

  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Components.Component
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Keys

  @moduledoc """
  A threat is a potential danger to an organisation. It can be linked to several components and
  assets. `ThreatShield.Threats` sets the links, see `ThreatShield.Links`.
  """

  schema "threats" do
    field :description, :string
    field :key, :string
    field :name, :string

    belongs_to :organisation, Organisation
    many_to_many :components, Component, join_through: "threat_components", on_replace: :delete
    many_to_many :assets, Asset, join_through: "threat_assets", on_replace: :delete

    # Why a threat is in the list of a component: `{:component, c}` or `{:asset, a}`. See
    # `ThreatShield.Threats.list_for_component/2`.
    field :origins, :any, virtual: true

    has_many :risks, ThreatShield.Risks.Risk

    timestamps()
  end

  @doc false
  def changeset(threat, attrs) do
    threat
    |> cast(attrs, [:key, :name, :description])
    |> Keys.validate()
    |> validate_required([:organisation, :name, :description])
    |> validate_length(:name, max: 60)
    |> validate_length(:description, max: 4000)
  end

  import Ecto.Query

  def from() do
    from(e in __MODULE__, as: :threat)
  end

  def get(id) do
    from(e in __MODULE__, as: :threat, where: e.id == ^id)
  end

  def for_user(query, user_id) do
    join(query, :inner, [threat: t], assoc(t, :organisation), as: :organisation)
    |> Organisation.for_user(user_id)
  end

  def for_user(query, user_id, right) do
    join(query, :inner, [threat: t], assoc(t, :organisation), as: :organisation)
    |> Organisation.for_user(user_id, right)
  end

  def for_organisation(query, org_id) do
    where(query, organisation_id: ^org_id)
  end

  def join_organisation(query) do
    if has_named_binding?(query, :organisation) do
      query
    else
      join(query, :inner, [threat: t], assoc(t, :organisation), as: :organisation)
    end
  end

  def where_organisation(query, org_id) do
    join_organisation(query)
    |> where([organisation: o], o.id == ^org_id)
  end

  @doc """
  Only threats that are linked to one of the components.
  """
  def where_component(query, component_ids) when is_list(component_ids) do
    linked =
      from(l in "threat_components", where: l.component_id in ^component_ids, select: l.threat_id)

    where(query, [threat: t], t.id in subquery(linked))
  end

  def where_component(query, component_id), do: where_component(query, [component_id])

  @doc """
  Only threats that are linked to one of the assets.
  """
  def where_asset(query, asset_ids) when is_list(asset_ids) do
    linked = from(l in "threat_assets", where: l.asset_id in ^asset_ids, select: l.threat_id)
    where(query, [threat: t], t.id in subquery(linked))
  end

  def where_asset(query, asset_id), do: where_asset(query, [asset_id])

  @doc """
  Threats that are linked to one of the components or one of the assets.
  """
  def where_component_or_asset(query, component_ids, asset_ids) do
    by_component =
      from(l in "threat_components", where: l.component_id in ^component_ids, select: l.threat_id)

    by_asset = from(l in "threat_assets", where: l.asset_id in ^asset_ids, select: l.threat_id)

    where(query, [threat: t], t.id in subquery(by_component) or t.id in subquery(by_asset))
  end

  def with_links(query), do: preload(query, [:components, :assets])

  def with_organisation(query) do
    query
    |> preload([organisation: o], organisation: o)
  end

  def preload_membership(query) do
    query
    |> preload([organisation: o, memberships: m], organisation: {o, :memberships})
  end

  def with_organisation_and_risks(query) do
    query
    |> join(:left, [threat: t], assoc(t, :risks), as: :risks)
    |> preload([organisation: o, risks: r],
      organisation: o,
      risks: {r, owner_member: :user}
    )
  end

  def with_org_components(query) do
    query
    |> join(:left, [organisation: o], assoc(o, :components), as: :components)
    |> preload([organisation: o, components: s], organisation: {o, components: s})
  end

  def with_org_assets(query) do
    query
    |> join(:left, [organisation: o], assoc(o, :assets), as: :assets)
    |> preload([organisation: o, assets: a], organisation: {o, assets: a})
  end

  def select(query) do
    select(query, [threat: t], t)
  end
end
