defmodule ThreatShield.Threats do
  @moduledoc """
  The Threats context.
  """

  import Ecto.Query, warn: false

  alias ThreatShield.Keys
  alias ThreatShield.Links
  alias ThreatShield.Page
  alias ThreatShield.Repo
  alias ThreatShield.Scope

  alias ThreatShield.Threats.Threat
  alias ThreatShield.Accounts.User
  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Components.Component
  alias ThreatShield.Assets.Asset

  def get_threat!(%User{id: user_id}, threat_id) do
    Threat.get(threat_id)
    |> Threat.for_user(user_id)
    |> Threat.with_links()
    |> Threat.with_organisation_and_risks()
    |> Threat.with_org_components()
    |> Threat.with_org_assets()
    |> Threat.preload_membership()
    |> Repo.one!()
  end

  def list_threats(%User{id: user_id}, %Organisation{id: org_id}) do
    Threat.from()
    |> Threat.for_user(user_id)
    |> Threat.for_organisation(org_id)
    |> Threat.with_links()
    |> Threat.with_organisation_and_risks()
    |> Threat.with_org_components()
    |> Threat.with_org_assets()
    |> Repo.all()
  end

  @doc """
  Returns the threats of a component, of its parts, and of the assets that they hold. The field
  `origins` of each threat says why it is in the list, see `Threat`.
  """
  def list_for_component(%User{id: user_id}, %Component{id: id, organisation_id: org_id}) do
    components = Repo.all(from c in Component, where: c.organisation_id == ^org_id)
    below = for {c, _depth} <- Component.tree(components, id), do: c.id
    component_ids = [id | below]

    asset_ids =
      Repo.all(
        from l in "asset_components",
          where: l.component_id in ^component_ids,
          select: l.asset_id,
          distinct: true
      )

    Threat.from()
    |> Threat.for_user(user_id)
    |> Threat.where_organisation(org_id)
    |> Threat.where_component_or_asset(component_ids, asset_ids)
    |> Threat.with_links()
    |> Repo.all()
    |> Enum.map(fn %Threat{} = threat ->
      origins =
        Enum.sort_by(
          for(c <- threat.components, c.id in component_ids, do: {:component, c}),
          fn {:component, c} -> c.id != id end
        ) ++ for(a <- threat.assets, a.id in asset_ids, do: {:asset, a})

      %Threat{threat | origins: origins}
    end)
  end

  def find_by_asset(%User{id: user_id}, %Asset{id: asset_id, organisation_id: org_id}) do
    Threat.from()
    |> Threat.for_user(user_id)
    |> Threat.where_organisation(org_id)
    |> Threat.where_asset(asset_id)
    |> Threat.with_links()
    |> Repo.all()
  end

  @doc """
  Returns one page of the threats of the organisation of the scope. `filters` is a keyword
  list of fields and values.
  """
  def list_page(%Scope{} = scope, filters, page, page_size) do
    {component_id, filters} = Keyword.pop(filters, :component_id)
    {asset_id, filters} = Keyword.pop(filters, :asset_id)

    scope
    |> scope_query(Threat.from())
    |> where(^filters)
    |> then(&if(component_id, do: Threat.where_component(&1, component_id), else: &1))
    |> then(&if(asset_id, do: Threat.where_asset(&1, asset_id), else: &1))
    |> Page.fetch(page, page_size)
  end

  @doc """
  Returns `{:ok, threat}` if the threat belongs to the organisation of the scope, else
  `{:error, :not_found}`.
  """
  def fetch_threat(%Scope{} = scope, id) do
    case scope |> scope_query(Threat.get(id)) |> Repo.one() do
      nil -> {:error, :not_found}
      threat -> {:ok, threat}
    end
  end

  defp scope_query(%Scope{user: user, organisation: organisation}, query) do
    query
    |> Threat.for_user(user.id)
    |> Threat.for_organisation(organisation.id)
    |> Threat.with_organisation()
    |> Threat.with_links()
  end

  def count_all_threats(%Organisation{id: org_id}) do
    Threat.from()
    |> Threat.where_organisation(org_id)
    |> Repo.aggregate(:count, :id)
  end

  @doc """
  Creates a threat. With the option `auto_key: true`, it gets the next key if it has none.

  `attrs` can link it with `component_ids` and `asset_ids`, see `ThreatShield.Links`.
  """
  def create_threat(
        %User{id: user_id},
        %Organisation{id: org_id} = organisation,
        attrs \\ %{},
        opts \\ []
      ) do
    Repo.transaction(fn ->
      Organisation.get(org_id)
      |> Organisation.for_user(user_id, :create_threat)
      |> Repo.one!()

      %Threat{organisation: organisation, components: [], assets: []}
      |> Threat.changeset(attrs)
      |> put_links(attrs, org_id)
      |> Keys.insert_or_rollback(org_id, opts)
    end)
  end

  @doc """
  Creates a threat with the given name and description, and the next key, for the scope: for its
  organisation and, if the scope has them, for its component and its asset.
  """
  def add_threat_with_name_and_description(%Scope{} = scope, name, description) do
    attrs = %{
      name: name,
      description: description,
      component_ids: if(scope.component, do: [scope.component.id], else: []),
      asset_ids: if(scope.asset, do: [scope.asset.id], else: [])
    }

    create_threat(scope.user, scope.organisation, attrs, auto_key: true)
  end

  @doc """
  Updates a threat. `component_ids` and `asset_ids` in `attrs` replace its links.
  """
  def update_threat(%User{id: user_id}, %Threat{id: threat_id}, attrs) do
    Repo.transaction(fn ->
      %Threat{organisation_id: org_id} =
        threat =
        Threat.get(threat_id)
        |> Threat.for_user(user_id, :edit_threat)
        |> Repo.one!()
        |> Repo.preload([:organisation, :components, :assets])

      threat
      |> Threat.changeset(attrs)
      |> put_links(attrs, org_id)
      |> Keys.update_or_rollback()
    end)
  end

  def delete_threat_by_id(%User{id: user_id}, threat_id) do
    case Threat.get(threat_id)
         |> Threat.for_user(user_id, :delete_threat)
         |> Threat.select()
         |> Repo.delete_all() do
      {1, _} -> {:ok, 1}
      _ -> {:error, :unauthorized}
    end
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking threat changes.

  ## Examples

      iex> change_threat(threat)
      %Ecto.Changeset{data: %Threat{}}

  """
  def change_threat(%Threat{} = threat, attrs \\ %{}) do
    Threat.changeset(threat, attrs)
  end

  # The linked components and assets must belong to the organisation.
  defp put_links(changeset, attrs, org_id) do
    changeset
    |> Links.put(attrs, :component_ids, :components, Component, org_id)
    |> Links.put(attrs, :asset_ids, :assets, Asset, org_id)
  end
end
