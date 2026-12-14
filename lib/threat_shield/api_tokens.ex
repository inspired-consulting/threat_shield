defmodule ThreatShield.ApiTokens do
  @moduledoc """
  The context of the personal tokens for the REST API.
  """

  import Ecto.Query, warn: false

  alias ThreatShield.Accounts.{Membership, User}
  alias ThreatShield.ApiTokens.ApiToken
  alias ThreatShield.Repo
  alias ThreatShield.Scope

  @doc """
  Returns the tokens of the user for all organisations, also the expired ones.
  """
  def list_tokens(%User{id: user_id}) do
    ApiToken.from()
    |> ApiToken.for_user(user_id)
    |> ApiToken.with_organisation()
    |> order_by([api_token: t], desc: t.id)
    |> Repo.all()
  end

  def change_token(attrs \\ %{}), do: ApiToken.changeset(%ApiToken{}, attrs)

  @doc """
  Creates a token for the user and the organisation with the given `organisation_id`. Every
  member may do this, because a token never has more rights than its user.

  Returns `{:ok, token, secret}`. The secret cannot be read again later.
  """
  def create_token(%User{} = user, attrs) do
    {secret, changeset} = attrs |> change_token() |> put_membership(user) |> ApiToken.put_secret()

    with {:ok, token} <- Repo.insert(changeset) do
      {:ok, token, secret}
    end
  end

  defp put_membership(%Ecto.Changeset{valid?: false} = changeset, _user), do: changeset

  defp put_membership(changeset, %User{id: user_id}) do
    org_id = Ecto.Changeset.get_field(changeset, :organisation_id)

    case Repo.get_by(Membership, user_id: user_id, organisation_id: org_id) do
      nil -> Ecto.Changeset.add_error(changeset, :organisation_id, "is invalid")
      membership -> Ecto.Changeset.put_change(changeset, :membership_id, membership.id)
    end
  end

  @doc """
  Deletes a token of the user. It is invalid immediately.
  """
  def revoke_token(%User{id: user_id}, id) do
    case ApiToken.get(id)
         |> ApiToken.for_user(user_id)
         |> ApiToken.select()
         |> Repo.delete_all() do
      {1, [token]} -> {:ok, token}
      {0, _} -> {:error, :not_found}
    end
  end

  @doc """
  Finds the valid token for the secret of an API request.

  Returns the token and the scope of its user and organisation, with the current role.
  """
  def authenticate(secret) when is_binary(secret) do
    token =
      ApiToken.from()
      |> ApiToken.where_secret(secret)
      |> ApiToken.where_valid()
      |> preload(membership: [:user, :organisation])
      |> Repo.one()

    case token do
      nil ->
        {:error, :unauthorized}

      %ApiToken{membership: membership} ->
        touch(token)
        {:ok, token, scope(membership)}
    end
  end

  defp scope(%Membership{user: user, organisation: organisation} = membership) do
    %Scope{
      id: to_string(organisation.id),
      user: user,
      organisation: organisation,
      membership: membership
    }
  end

  # Writes at most once per minute, so that not every request causes a write.
  defp touch(%ApiToken{id: id}) do
    now = DateTime.utc_now(:second)
    minute_ago = DateTime.add(now, -60)

    ApiToken.get(id)
    |> where([api_token: t], is_nil(t.last_used_at) or t.last_used_at < ^minute_ago)
    |> Repo.update_all(set: [last_used_at: now])
  end
end
