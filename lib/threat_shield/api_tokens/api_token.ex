defmodule ThreatShield.ApiTokens.ApiToken do
  @moduledoc """
  A personal token for the REST API.

  It belongs to a membership: it gives access to one organisation, with the current role
  of the user. Only the hash of the token is stored.
  """
  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query

  alias ThreatShield.Accounts.Membership

  @prefix "ts_"
  @rand_size 32
  @validity_in_days [30, 90, 365]

  schema "api_tokens" do
    field :name, :string
    field :token_hash, :binary, redact: true
    field :read_only, :boolean, default: true
    field :expires_at, :utc_datetime
    field :last_used_at, :utc_datetime

    # Only for the form. `ApiTokens.create_token/2` finds the membership of the user with it.
    field :organisation_id, :integer, virtual: true
    field :valid_days, :integer, virtual: true, default: 90

    belongs_to :membership, Membership

    timestamps(updated_at: false, type: :utc_datetime)
  end

  @doc """
  The periods that a user can choose for a new token, in days.
  """
  def validity_in_days(), do: @validity_in_days

  @doc false
  def changeset(token, attrs) do
    token
    |> cast(attrs, [:name, :organisation_id, :read_only, :valid_days])
    |> validate_required([:name, :organisation_id, :read_only, :valid_days])
    |> validate_length(:name, max: 60)
    |> validate_inclusion(:valid_days, @validity_in_days)
  end

  @doc """
  Adds a new secret and the expiry date. Returns the secret and the changeset.
  """
  def put_secret(%Ecto.Changeset{} = changeset) do
    secret = @prefix <> Base.url_encode64(:crypto.strong_rand_bytes(@rand_size), padding: false)

    expires_at =
      DateTime.utc_now(:second) |> DateTime.add(get_field(changeset, :valid_days) || 0, :day)

    {secret, change(changeset, token_hash: hash(secret), expires_at: expires_at)}
  end

  def hash(secret), do: :crypto.hash(:sha256, secret)

  # queries

  def from() do
    from(t in __MODULE__, as: :api_token)
  end

  def get(id) do
    from(t in __MODULE__, as: :api_token, where: t.id == ^id)
  end

  def where_secret(query, secret) do
    where(query, [api_token: t], t.token_hash == ^hash(secret))
  end

  def where_valid(query) do
    where(query, [api_token: t], t.expires_at > ^DateTime.utc_now())
  end

  @doc """
  Only the tokens of the user. Other members of the organisation cannot see them.
  """
  def for_user(query, user_id) do
    query
    |> join(:inner, [api_token: t], assoc(t, :membership), as: :membership)
    |> where([membership: m], m.user_id == ^user_id)
  end

  def with_organisation(query) do
    query
    |> join(:inner, [membership: m], assoc(m, :organisation), as: :organisation)
    |> preload([membership: m, organisation: o], membership: {m, organisation: o})
  end

  def select(query) do
    select(query, [api_token: t], t)
  end
end
