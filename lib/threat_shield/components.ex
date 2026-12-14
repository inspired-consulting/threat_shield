defmodule ThreatShield.Components do
  @moduledoc """
  The Components context.
  """

  import Ecto.Query, warn: false
  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Keys
  alias ThreatShield.Page
  alias ThreatShield.Repo
  alias ThreatShield.Scope

  alias ThreatShield.Accounts.User
  alias ThreatShield.Components.Component

  def get_component!(%User{id: user_id}, component_id) do
    Component.get(component_id)
    |> Component.for_user(user_id)
    |> Component.with_assets()
    |> Component.with_threats()
    |> Component.preload_organisation()
    |> Component.with_org_components()
    |> Component.preload_membership()
    |> Repo.one!()
  end

  def list_components(%User{id: user_id}, %Organisation{id: org_id}) do
    Component.from()
    |> Component.for_user(user_id)
    |> Component.for_organisation(org_id)
    |> Component.with_assets()
    |> Component.with_threats()
    |> Repo.all()
  end

  @doc """
  Returns one page of the components of the organisation of the scope. `filters` is a keyword
  list of fields and values.
  """
  def list_page(%Scope{} = scope, filters, page, page_size) do
    scope
    |> scope_query(Component.from())
    |> where(^filters)
    |> Page.fetch(page, page_size)
  end

  @doc """
  Returns `{:ok, component}` if the component belongs to the organisation of the scope, else
  `{:error, :not_found}`.
  """
  def fetch_component(%Scope{} = scope, id) do
    case scope |> scope_query(Component.get(id)) |> Repo.one() do
      nil -> {:error, :not_found}
      component -> {:ok, component}
    end
  end

  defp scope_query(%Scope{user: user, organisation: organisation}, query) do
    query
    |> Component.for_user(user.id)
    |> Component.for_organisation(organisation.id)
  end

  @doc """
  Creates a component. With the option `auto_key: true`, it gets the next key if it has none.

  ## Examples

      iex> create_component(%{field: value})
      {:ok, %Component{}}

      iex> create_component(%{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def create_component(%User{id: user_id}, %Organisation{id: org_id}, attrs \\ %{}, opts \\ []) do
    Repo.transaction(fn ->
      organisation =
        Organisation.get(org_id)
        |> Organisation.for_user(user_id, :create_component)
        |> Repo.one!()

      %Component{}
      |> Component.changeset(attrs)
      |> Ecto.Changeset.put_assoc(:organisation, organisation)
      |> Keys.insert_or_rollback(org_id, opts)
    end)
  end

  @doc """
  Updates a component.

  ## Examples

      iex> update_component(component, %{field: new_value})
      {:ok, %Component{}}

      iex> update_component(component, %{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def update_component(%User{id: user_id}, %Component{id: component_id}, attrs) do
    Repo.transaction(fn ->
      Component.get(component_id)
      |> Component.for_user(user_id, :edit_component)
      |> Repo.one!()
      |> Component.changeset(attrs)
      |> Keys.update_or_rollback()
    end)
  end

  def delete_component_by_id!(%User{id: user_id}, id) do
    Component.get(id)
    |> Component.for_user(user_id, :delete_component)
    |> Component.select()
    |> Repo.delete_all()
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking component changes.

  ## Examples

      iex> change_component(component)
      %Ecto.Changeset{data: %Component{}}

  """
  def change_component(%Component{} = component, attrs \\ %{}) do
    Component.changeset(component, attrs)
  end
end
