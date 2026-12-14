defmodule ThreatShield.Mitigations do
  @moduledoc """
  The Mitigations context.
  """

  import Ecto.Query, warn: false
  alias ThreatShield.Accounts.{User, Organisation}
  alias ThreatShield.Risks.Risk
  alias ThreatShield.Keys
  alias ThreatShield.Page
  alias ThreatShield.Repo
  alias ThreatShield.Scope

  alias ThreatShield.Mitigations.Mitigation

  @doc """
  Gets a single mitigation.

  Raises `Ecto.NoResultsError` if the Mitigation does not exist.

  ## Examples

      iex> get_mitigation!(123)
      %Mitigation{}

      iex> get_mitigation!(456)
      ** (Ecto.NoResultsError)

  """
  def get_mitigation!(%User{id: user_id}, id) do
    Mitigation.get(id)
    |> Mitigation.for_user(user_id)
    |> Mitigation.preload_risk()
    |> Mitigation.preload_full_threat()
    |> Mitigation.preload_membership()
    |> Repo.one!()
  end

  def get_all_mitigations(%User{id: user_id}, org_id) do
    Mitigation.from()
    |> Mitigation.for_user(user_id)
    |> Mitigation.where_organisation(org_id)
    |> Mitigation.preload_risk()
    |> Repo.all()
  end

  @doc """
  Returns one page of the mitigations of the organisation of the scope. `filters` is a keyword
  list of fields and values.
  """
  def list_page(%Scope{} = scope, filters, page, page_size) do
    scope
    |> scope_query(Mitigation.from())
    |> where(^filters)
    |> Page.fetch(page, page_size)
  end

  @doc """
  Returns `{:ok, mitigation}` if the mitigation belongs to the organisation of the scope, else
  `{:error, :not_found}`.
  """
  def fetch_mitigation(%Scope{} = scope, id) do
    case scope |> scope_query(Mitigation.get(id)) |> Repo.one() do
      nil -> {:error, :not_found}
      mitigation -> {:ok, mitigation}
    end
  end

  defp scope_query(%Scope{user: user, organisation: organisation}, query) do
    query
    |> Mitigation.for_user(user.id)
    |> Mitigation.where_organisation(organisation.id)
  end

  def count_all_mitigations(%Organisation{id: org_id}) do
    Mitigation.from()
    |> Mitigation.where_organisation(org_id)
    |> Repo.aggregate(:count, :id)
  end

  @doc """
  Creates a mitigation. With the option `auto_key: true`, it gets the next key if it has none.

  ## Examples

      iex> create_mitigation(%{field: value})
      {:ok, %Mitigation{}}

      iex> create_mitigation(%{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def create_mitigation(%User{id: user_id}, %Risk{id: risk_id}, attrs \\ %{}, opts \\ []) do
    Repo.transaction(fn ->
      risk =
        Risk.get(risk_id)
        |> Risk.for_user(user_id, :create_mitigation)
        |> Repo.one!()

      %Mitigation{organisation_id: risk.organisation_id}
      |> Mitigation.changeset(attrs)
      |> update_implementation_status()
      |> Ecto.Changeset.put_assoc(:risk, risk)
      |> Keys.insert_or_rollback(risk.organisation_id, opts)
    end)
  end

  @doc """
  Updates a mitigation.

  ## Examples

      iex> update_mitigation(mitigation, %{field: new_value})
      {:ok, %Mitigation{}}

      iex> update_mitigation(mitigation, %{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def update_mitigation(%User{id: user_id}, %Mitigation{id: mitigation_id}, attrs) do
    Repo.transaction(fn ->
      Mitigation.get(mitigation_id)
      |> Mitigation.for_user(user_id, :edit_mitigation)
      |> Repo.one!()
      |> Mitigation.changeset(attrs)
      |> update_implementation_status()
      |> Keys.update_or_rollback()
    end)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking mitigation changes.

  ## Examples

      iex> change_mitigation(mitigation)
      %Ecto.Changeset{data: %Mitigation{}}

  """
  def change_mitigation(%Mitigation{} = mitigation, attrs \\ %{}) do
    Mitigation.changeset(mitigation, attrs)
    |> update_implementation_status()
  end

  def delete_mitigation_by_id!(%User{id: user_id}, id) do
    Mitigation.get(id)
    |> Mitigation.for_user(user_id, :delete_mitigation)
    |> Mitigation.select()
    |> Repo.delete_all()
  end

  # Internal

  defp update_implementation_status(%Ecto.Changeset{} = mitigation_cs) do
    %Mitigation{} = mitigation = Ecto.Changeset.apply_changes(mitigation_cs)

    implemented =
      case(to_string(mitigation.status)) do
        "implemented" ->
          true

        "verified" ->
          true

        _ ->
          false
      end

    mitigation_cs
    |> Ecto.Changeset.put_change(:is_implemented, implemented)
  end
end
