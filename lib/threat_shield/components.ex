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

  @doc """
  Returns all components of the organisation, the systems and their parts, with their assets and
  threats. `Component.tree/2` sorts them.
  """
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
    {system, filters} = Keyword.pop(filters, :system)

    scope
    |> scope_query(Component.from())
    |> where(^filters)
    |> where_system(system)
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

  defp where_system(query, nil), do: query
  defp where_system(query, true), do: where(query, [component: c], is_nil(c.parent_id))
  defp where_system(query, false), do: where(query, [component: c], not is_nil(c.parent_id))

  defp scope_query(%Scope{user: user, organisation: organisation}, query) do
    query
    |> Component.for_user(user.id)
    |> Component.for_organisation(organisation.id)
  end

  @doc """
  Creates a component. With the option `auto_key: true`, it gets the next key if it has none.

  `attrs` can have a `parent_id`, a component of the same organisation. Without it, the
  component is a system.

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
      |> put_parent(attrs, org_id)
      |> Keys.insert_or_rollback(org_id, opts)
    end)
  end

  @doc """
  Updates a component. A new `parent_id` in `attrs` moves it, also with all its parts. `nil`
  makes it a system.

  ## Examples

      iex> update_component(component, %{field: new_value})
      {:ok, %Component{}}

      iex> update_component(component, %{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def update_component(%User{id: user_id}, %Component{id: component_id}, attrs) do
    Repo.transaction(fn ->
      %Component{organisation_id: org_id} =
        component =
        Component.get(component_id)
        |> Component.for_user(user_id, :edit_component)
        |> Repo.one!()

      component
      |> Component.changeset(attrs)
      |> put_parent(attrs, org_id)
      |> check_loop()
      |> Keys.update_or_rollback()
    end)
  end

  # The parent is not cast, because it must belong to the same organisation.
  defp put_parent(changeset, attrs, org_id) do
    case fetch_parent_id(attrs) do
      :absent ->
        changeset

      {:ok, nil} ->
        Ecto.Changeset.put_change(changeset, :parent_id, nil)

      :invalid ->
        Ecto.Changeset.add_error(changeset, :parent_id, "is invalid")

      {:ok, id} ->
        if Repo.exists?(id |> Component.get() |> Component.for_organisation(org_id)),
          do: Ecto.Changeset.put_change(changeset, :parent_id, id),
          else: Ecto.Changeset.add_error(changeset, :parent_id, "does not exist")
    end
  end

  defp fetch_parent_id(attrs) do
    value =
      cond do
        Map.has_key?(attrs, "parent_id") -> {:ok, attrs["parent_id"]}
        Map.has_key?(attrs, :parent_id) -> {:ok, attrs[:parent_id]}
        true -> :absent
      end

    case value do
      {:ok, empty} when empty in [nil, ""] -> {:ok, nil}
      {:ok, id} -> with :error <- Ecto.Type.cast(:id, id), do: :invalid
      :absent -> :absent
    end
  end

  # A component cannot be below itself. The lock makes the moves of an organisation run one
  # after another, so that two moves at the same time cannot create a loop either.
  defp check_loop(%Ecto.Changeset{changes: %{parent_id: parent_id}} = changeset)
       when not is_nil(parent_id) do
    %Component{id: id, organisation_id: org_id} = changeset.data

    Repo.one!(
      from o in Organisation, where: o.id == ^org_id, select: o.id, lock: "FOR NO KEY UPDATE"
    )

    parents =
      Repo.all(
        from c in Component, where: c.organisation_id == ^org_id, select: {c.id, c.parent_id}
      )
      |> Map.new()

    if below?(parent_id, id, parents, map_size(parents)),
      do:
        Ecto.Changeset.add_error(
          changeset,
          :parent_id,
          "cannot be the component or one of its parts"
        ),
      else: changeset
  end

  defp check_loop(changeset), do: changeset

  defp below?(id, id, _parents, _limit), do: true
  defp below?(nil, _id, _parents, _limit), do: false
  # More steps than components: there is a loop already.
  defp below?(_other, _id, _parents, 0), do: true
  defp below?(other, id, parents, limit), do: below?(parents[other], id, parents, limit - 1)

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
