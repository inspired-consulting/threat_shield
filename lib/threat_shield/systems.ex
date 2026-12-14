defmodule ThreatShield.Systems do
  @moduledoc """
  The Systems context.
  """

  import Ecto.Query, warn: false
  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Page
  alias ThreatShield.Repo
  alias ThreatShield.Scope

  alias ThreatShield.Accounts.User
  alias ThreatShield.Systems.System

  def get_system!(%User{id: user_id}, sys_id) do
    System.get(sys_id)
    |> System.for_user(user_id)
    |> System.with_assets()
    |> System.with_threats()
    |> System.preload_organisation()
    |> System.with_org_systems()
    |> System.preload_membership()
    |> Repo.one!()
  end

  def list_systems(%User{id: user_id}, %Organisation{id: org_id}) do
    System.from()
    |> System.for_user(user_id)
    |> System.for_organisation(org_id)
    |> System.with_assets()
    |> System.with_threats()
    |> Repo.all()
  end

  @doc """
  Returns one page of the systems of the organisation of the scope. `filters` is a keyword
  list of fields and values.
  """
  def list_page(%Scope{} = scope, filters, page, page_size) do
    scope
    |> scope_query(System.from())
    |> where(^filters)
    |> Page.fetch(page, page_size)
  end

  @doc """
  Returns `{:ok, system}` if the system belongs to the organisation of the scope, else
  `{:error, :not_found}`.
  """
  def fetch_system(%Scope{} = scope, id) do
    case scope |> scope_query(System.get(id)) |> Repo.one() do
      nil -> {:error, :not_found}
      system -> {:ok, system}
    end
  end

  defp scope_query(%Scope{user: user, organisation: organisation}, query) do
    query
    |> System.for_user(user.id)
    |> System.for_organisation(organisation.id)
  end

  @doc """
  Creates a system.

  ## Examples

      iex> create_system(%{field: value})
      {:ok, %System{}}

      iex> create_system(%{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def create_system(%User{id: user_id}, %Organisation{id: org_id}, attrs \\ %{}) do
    Repo.transaction(fn ->
      organisation =
        Organisation.get(org_id)
        |> Organisation.for_user(user_id, :create_system)
        |> Repo.one!()

      %System{}
      |> System.changeset(attrs)
      |> Ecto.Changeset.put_assoc(:organisation, organisation)
      |> Repo.insert_or_rollback()
    end)
  end

  @doc """
  Updates a system.

  ## Examples

      iex> update_system(system, %{field: new_value})
      {:ok, %System{}}

      iex> update_system(system, %{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def update_system(%User{id: user_id}, %System{id: sys_id}, attrs) do
    System.get(sys_id)
    |> System.for_user(user_id, :edit_system)
    |> Repo.one!()
    |> System.changeset(attrs)
    |> Repo.update()
  end

  def delete_sys_by_id!(%User{id: user_id}, id) do
    System.get(id)
    |> System.for_user(user_id, :delete_system)
    |> System.select()
    |> Repo.delete_all()
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking system changes.

  ## Examples

      iex> change_system(system)
      %Ecto.Changeset{data: %System{}}

  """
  def change_system(%System{} = system, attrs \\ %{}) do
    System.changeset(system, attrs)
  end
end
