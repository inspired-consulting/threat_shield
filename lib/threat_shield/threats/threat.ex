defmodule ThreatShield.Threats.Threat do
  use Ecto.Schema
  import Ecto.Changeset

  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Components.Component
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Keys

  @moduledoc """
  A threat is a potential danger to an organisation, a component or an asset.
  """

  schema "threats" do
    field :description, :string
    field :key, :string
    field :name, :string

    belongs_to :organisation, Organisation
    belongs_to :component, Component
    belongs_to :asset, Asset

    has_many :risks, ThreatShield.Risks.Risk

    timestamps()
  end

  @doc false
  def changeset(threat, attrs) do
    threat
    |> cast(attrs, [:key, :name, :description, :component_id, :asset_id])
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

  def where_asset(query, asset_id) do
    query
    |> where([threat: t], t.asset_id == ^asset_id)
  end

  def where_component(query, component_id) do
    query
    |> where([threat: t], t.component_id == ^component_id)
  end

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
    |> preload([organisation: o, risks: r], organisation: o, risks: r)
  end

  def with_component(query) do
    query
    |> join(:left, [threat: t], assoc(t, :component), as: :component)
    |> preload([component: s], component: s)
  end

  def with_asset(query) do
    query
    |> join(:left, [threat: t], assoc(t, :asset), as: :asset)
    |> preload([asset: a], asset: a)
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
