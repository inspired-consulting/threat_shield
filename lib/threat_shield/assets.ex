defmodule ThreatShield.Assets do
  @moduledoc """
  The Assets context.
  """

  import Ecto.Query, warn: false
  alias ThreatShield.Keys
  alias ThreatShield.Links
  alias ThreatShield.Page
  alias ThreatShield.Repo
  alias ThreatShield.Scope

  alias ThreatShield.Assets.Asset
  alias ThreatShield.Accounts.User
  alias ThreatShield.Components.Component
  alias ThreatShield.Accounts.Organisation

  def get_asset!(%User{id: user_id}, asset_id) do
    Asset.get(asset_id)
    |> Asset.for_user(user_id)
    |> Asset.preload_organisation()
    |> Asset.with_links()
    |> Asset.with_threats()
    |> Asset.with_org_components()
    |> Asset.with_org_assets()
    |> Asset.preload_membership()
    |> Repo.one!()
  end

  def list_assets(%User{id: user_id}, %Organisation{id: org_id}) do
    Asset.from()
    |> Asset.for_user(user_id)
    |> Asset.for_organisation(org_id)
    |> Asset.with_threats()
    |> Asset.with_links()
    |> Repo.all()
  end

  @doc """
  Returns the assets of a component and of its parts. The field `origins` of each asset says
  why it is in the list, see `Asset`.
  """
  def list_for_component(%User{id: user_id}, %Component{id: id, organisation_id: org_id}) do
    components = Repo.all(from c in Component, where: c.organisation_id == ^org_id)
    component_ids = [id | for({c, _depth} <- Component.tree(components, id), do: c.id)]

    Asset.from()
    |> Asset.for_user(user_id)
    |> Asset.for_organisation(org_id)
    |> Asset.where_component(component_ids)
    |> Asset.with_threats()
    |> Asset.with_links()
    |> Repo.all()
    |> Enum.map(fn %Asset{} = asset ->
      origins =
        asset.components
        |> Enum.filter(&(&1.id in component_ids))
        |> Enum.sort_by(&(&1.id != id))
        |> Enum.map(&{:component, &1})

      %Asset{asset | origins: origins}
    end)
  end

  @doc """
  Returns one page of the assets of the organisation of the scope. `filters` is a keyword
  list of fields and values.
  """
  def list_page(%Scope{} = scope, filters, page, page_size) do
    {component_id, filters} = Keyword.pop(filters, :component_id)

    scope
    |> scope_query(Asset.from())
    |> where(^filters)
    |> then(&if(component_id, do: Asset.where_component(&1, component_id), else: &1))
    |> Page.fetch(page, page_size)
  end

  @doc """
  Returns `{:ok, asset}` if the asset belongs to the organisation of the scope, else
  `{:error, :not_found}`.
  """
  def fetch_asset(%Scope{} = scope, id) do
    case scope |> scope_query(Asset.get(id)) |> Repo.one() do
      nil -> {:error, :not_found}
      asset -> {:ok, asset}
    end
  end

  defp scope_query(%Scope{user: user, organisation: organisation}, query) do
    query
    |> Asset.for_user(user.id)
    |> Asset.for_organisation(organisation.id)
    |> Asset.preload_organisation()
    |> Asset.with_links()
  end

  @doc """
  A new asset for the form, linked to the component if one is given.
  """
  def prepare_asset(component \\ nil) do
    %Asset{
      components: if(component, do: [component], else: []),
      criticality_loss: 0.0,
      criticality_theft: 0.0,
      criticality_publication: 0.0,
      criticality_overall: 0.0
    }
  end

  def change_asset(%Asset{} = asset, attrs \\ %{}) do
    Asset.changeset(asset, attrs)
    |> update_overall_criticality()
  end

  @doc """
  Creates an asset. With the option `auto_key: true`, it gets the next key if it has none.

  `attrs` can link it with `component_ids`, see `ThreatShield.Links`.
  """
  def create_asset(
        %User{id: user_id},
        %Organisation{id: org_id} = organisation,
        attrs \\ %{},
        opts \\ []
      ) do
    Repo.transaction(fn ->
      Organisation.get(org_id)
      |> Organisation.for_user(user_id, :create_asset)
      |> Repo.one!()

      %Asset{organisation: organisation, components: []}
      |> Asset.changeset(attrs)
      |> update_overall_criticality()
      |> Links.put(attrs, :component_ids, :components, Component, org_id)
      |> Keys.insert_or_rollback(org_id, opts)
    end)
  end

  @doc """
  Updates an asset. `component_ids` in `attrs` replace its links.
  """
  def update_asset(%User{id: user_id}, %Asset{id: asset_id}, attrs) do
    Repo.transaction(fn ->
      %Asset{organisation_id: org_id} =
        asset =
        Asset.get(asset_id)
        |> Asset.for_user(user_id, :edit_asset)
        |> Repo.one!()
        |> Repo.preload([:organisation, :components])

      asset
      |> Asset.changeset(attrs)
      |> update_overall_criticality()
      |> Links.put(attrs, :component_ids, :components, Component, org_id)
      |> Keys.update_or_rollback()
    end)
  end

  @doc """
  Creates an asset with the given name and description, and the next key, for the scope: for its
  organisation and, if the scope has one, for its component.
  """
  def add_asset_with_name_and_description(%Scope{} = scope, name, description) do
    attrs = %{
      name: name,
      description: description,
      component_ids: if(scope.component, do: [scope.component.id], else: [])
    }

    create_asset(scope.user, scope.organisation, attrs, auto_key: true)
  end

  defp update_overall_criticality(%Ecto.Changeset{} = asset_cs) do
    asset = Ecto.Changeset.apply_changes(asset_cs)
    crit = Asset.calc_overall_criticality(asset)

    asset_cs
    |> Ecto.Changeset.put_change(:criticality_overall, crit)
  end

  def delete_asset_by_id(%User{id: user_id}, asset_id) do
    Asset.get(asset_id)
    |> Asset.for_user(user_id, :delete_asset)
    |> Asset.select()
    |> Repo.delete_all()
  end
end
