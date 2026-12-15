defmodule ThreatShield.Assets.Asset do
  use Ecto.Schema
  use Gettext, backend: ThreatShieldWeb.Gettext
  import Ecto.Changeset

  alias ThreatShield.Components.Component
  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Keys

  @classifications [:public, :internal, :confidential, :strictly_confidential]
  @levels 1..5

  schema "assets" do
    field :key, :string
    field :name, :string
    field :description, :string
    # Protection need, from 1 to 5, see `levels/0`
    field :confidentiality, :integer
    field :integrity, :integer
    field :availability, :integer
    field :classification, Ecto.Enum, values: @classifications
    # Set by `ThreatShield.Owner`
    belongs_to :owner_member, ThreatShield.Accounts.Membership
    field :owner_text, :string
    field :last_review, :date
    field :next_review, :date

    many_to_many :threats, ThreatShield.Threats.Threat, join_through: "threat_assets"
    # Set by `ThreatShield.Assets`, see `ThreatShield.Links`.
    many_to_many :components, Component, join_through: "asset_components", on_replace: :delete

    # Why an asset is in the list of a component: `{:component, c}`. See
    # `ThreatShield.Assets.list_for_component/2`.
    field :origins, :any, virtual: true
    belongs_to :organisation, Organisation
    timestamps()
  end

  @fields ~w(key name description confidentiality integrity availability classification
              owner_text last_review next_review)a
  @protection ~w(confidentiality integrity availability)a

  @doc false
  def changeset(asset, attrs) do
    changeset =
      asset
      |> cast(attrs, @fields)
      |> Keys.validate()
      |> validate_required([:name, :description, :organisation])
      |> validate_length(:name, max: 60)
      |> validate_length(:description, max: 4000)
      |> validate_length(:owner_text, max: 100)

    Enum.reduce(@protection, changeset, &validate_inclusion(&2, &1, @levels))
  end

  def classifications(), do: @classifications
  def protection_fields(), do: @protection

  @doc """
  The levels of the protection need, with their names.
  """
  def levels() do
    [
      {1, dgettext("assets", "very low")},
      {2, dgettext("assets", "low")},
      {3, dgettext("assets", "medium")},
      {4, dgettext("assets", "high")},
      {5, dgettext("assets", "very high")}
    ]
  end

  def level_label(level) do
    case List.keyfind(levels(), level, 0) do
      {_, label} -> label
      nil -> nil
    end
  end

  def classification_label(:public), do: dgettext("assets", "public")
  def classification_label(:internal), do: dgettext("assets", "internal")
  def classification_label(:confidential), do: dgettext("assets", "confidential")

  def classification_label(:strictly_confidential),
    do: dgettext("assets", "strictly confidential")

  def classification_label(_none), do: nil

  @doc """
  The overall protection need: the highest of the three values, or `nil` if none is set.
  """
  def protection_need(%__MODULE__{} = asset) do
    case for(field <- @protection, value = Map.get(asset, field), value != nil, do: value) do
      [] -> nil
      values -> Enum.max(values)
    end
  end

  @doc """
  True if the next review is before `today`.
  """
  def review_due?(%__MODULE__{next_review: %Date{} = next}, %Date{} = today),
    do: Date.before?(next, today)

  def review_due?(_asset, _today), do: false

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

  def with_owner(query), do: preload(query, ^ThreatShield.Owner.preload())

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
