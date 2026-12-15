defmodule ThreatShield.Organisations do
  @moduledoc """
  The Organisations context.
  """

  import Ecto.Query, warn: false
  alias ThreatShield.Repo

  alias ThreatShield.Accounts.{User, Organisation, Membership, RBAC}
  alias ThreatShield.Risks.RiskScale

  @doc """
  Returns the list of organisations, where the user is a member of.

  ## Examples

      iex> list_organisations(user)
      [%Organisation{}, %Organisation{}]

  """

  def list_organisations(%User{} = user) do
    full_user =
      Repo.get(User, user.id)
      |> Repo.preload(:organisations)

    full_user.organisations
  end

  def list_organisations(_), do: []

  @doc """
  Returns all organisaitions for given admin.
  """
  def list_all_organisations(%User{} = admin) do
    with :ok <- RBAC.verify_permission(admin, :administer_platform) do
      Repo.all(Organisation)
    else
      _ -> {:error, :not_allowed}
    end
  end

  def get_organisation!(%User{id: user_id}, org_id) do
    Organisation.get(org_id)
    |> Organisation.for_user(user_id)
    |> Organisation.preload_membership()
    |> Organisation.with_components()
    |> Organisation.with_threats()
    |> Organisation.with_assets()
    |> Repo.one!()
  end

  def create_organisation(attrs \\ %{}, %User{} = current_user) do
    Repo.transaction(fn ->
      organisation =
        %Organisation{}
        |> Organisation.changeset(attrs)
        |> Repo.insert_or_rollback()

      %Membership{organisation: organisation, user: current_user, role: :owner}
      |> Membership.changeset(%{})
      |> Repo.insert_or_rollback()

      organisation
    end)
  end

  def update_organisation(
        %Organisation{id: org_id},
        %User{id: user_id},
        attrs
      ) do
    Repo.transaction(fn ->
      Organisation.get(org_id)
      |> Organisation.for_user(user_id, :edit_organisation)
      |> Repo.one!()
      |> Organisation.changeset(attrs)
      |> Repo.update_or_rollback()
    end)
  end

  @doc """
  Changes the risk scale of the organisation. Needs the right `:edit_risk_scale`.
  """
  def update_risk_scale(%User{id: user_id}, org_id, attrs) do
    Repo.transaction(fn ->
      Organisation.get(org_id)
      |> Organisation.for_user(user_id, :edit_risk_scale)
      |> Repo.one!()
      |> with_scale()
      |> Organisation.risk_scale_changeset(attrs)
      |> Repo.update_or_rollback()
    end)
  end

  @doc """
  A changeset of the risk scale for a form. It starts with the default scale if the
  organisation has none.
  """
  def change_risk_scale(%Organisation{} = organisation, attrs \\ %{}) do
    organisation
    |> with_scale()
    |> Organisation.risk_scale_changeset(attrs)
  end

  defp with_scale(%Organisation{} = organisation),
    do: %Organisation{organisation | risk_scale: RiskScale.of(organisation)}

  def change_organisation(%Organisation{} = organisation, attrs \\ %{}) do
    Organisation.changeset(organisation, attrs)
  end

  def delete_org_by_id!(%User{id: user_id}, id) do
    Organisation.get(id)
    |> Organisation.for_user(user_id, :delete_organisation)
    |> Organisation.select()
    |> Repo.delete_all()
  end
end
