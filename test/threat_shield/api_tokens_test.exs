defmodule ThreatShield.ApiTokensTest do
  use ThreatShield.DataCase

  import ThreatShield.AccountsFixtures
  import ThreatShield.ApiTokensFixtures
  import ThreatShield.MembersFixtures
  import ThreatShield.OrganisationsFixtures

  alias ThreatShield.Accounts
  alias ThreatShield.Accounts.Membership
  alias ThreatShield.ApiTokens
  alias ThreatShield.ApiTokens.ApiToken

  setup do
    user = user_fixture()
    %{user: user, organisation: organisation_fixture(user)}
  end

  test "stores only the hash, and the secret gives the scope", %{user: user, organisation: org} do
    assert {:ok, token, "ts_" <> _ = secret} =
             ApiTokens.create_token(user, %{
               name: "Import",
               organisation_id: org.id,
               valid_days: 30
             })

    assert token.read_only
    assert DateTime.diff(token.expires_at, DateTime.utc_now(), :day) in 29..30

    stored = Repo.get!(ApiToken, token.id)
    assert stored.token_hash == ApiToken.hash(secret)
    refute stored.token_hash == secret

    assert {:ok, %ApiToken{}, scope} = ApiTokens.authenticate(secret)
    assert scope.user.id == user.id
    assert scope.organisation.id == org.id
    assert scope.membership.role == :owner
    assert Repo.get!(ApiToken, token.id).last_used_at

    assert {:error, :unauthorized} = ApiTokens.authenticate(secret <> "x")
    assert {:error, :unauthorized} = ApiTokens.authenticate("")
  end

  test "rejects invalid values", %{user: user} do
    assert {:error, changeset} = ApiTokens.create_token(user, %{name: "", valid_days: 9999})
    assert %{name: [_], organisation_id: [_], valid_days: [_]} = errors_on(changeset)
  end

  test "an expired or revoked token is invalid", %{user: user, organisation: org} do
    secret = api_token_fixture(user, org)
    Repo.update_all(ApiToken, set: [expires_at: DateTime.utc_now(:second)])
    assert {:error, :unauthorized} = ApiTokens.authenticate(secret)

    secret = api_token_fixture(user, org)
    [token, _expired] = ApiTokens.list_tokens(user)
    assert {:ok, _} = ApiTokens.revoke_token(user, token.id)
    assert {:error, :unauthorized} = ApiTokens.authenticate(secret)
    assert {:error, :not_found} = ApiTokens.revoke_token(user, token.id)
  end

  test "another user can neither see, revoke, nor create tokens", %{user: user, organisation: org} do
    api_token_fixture(user, org)
    [token] = ApiTokens.list_tokens(user)

    member = user_fixture()
    membership_fixture(org, member, :owner)
    assert ApiTokens.list_tokens(member) == []
    assert {:error, :not_found} = ApiTokens.revoke_token(member, token.id)

    assert {:error, changeset} =
             ApiTokens.create_token(user_fixture(), %{name: "x", organisation_id: org.id})

    assert errors_on(changeset) == %{organisation_id: ["is invalid"]}
  end

  test "the token follows the role and ends with the membership", %{organisation: org} do
    member = user_fixture()
    membership = membership_fixture(org, member, :editor)
    secret = api_token_fixture(member, org)

    membership |> Ecto.Changeset.change(role: :viewer) |> Repo.update!()
    assert {:ok, _, %{membership: %Membership{role: :viewer}}} = ApiTokens.authenticate(secret)

    Repo.delete!(membership)
    assert {:error, :unauthorized} = ApiTokens.authenticate(secret)
    assert Repo.all(ApiToken) == []
  end

  test "a password reset revokes the tokens of this user only", %{user: user, organisation: org} do
    member = user_fixture()
    membership_fixture(org, member, :editor)
    other_secret = api_token_fixture(member, org)
    secret = api_token_fixture(user, org)

    {:ok, _} = Accounts.reset_user_password(user, %{password: "new valid password"})

    assert {:error, :unauthorized} = ApiTokens.authenticate(secret)
    assert {:ok, _, _} = ApiTokens.authenticate(other_secret)
  end
end
