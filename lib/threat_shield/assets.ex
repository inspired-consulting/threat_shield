defmodule ThreatShield.Assets do
  @moduledoc """
  The Assets context.
  """

  import Ecto.Query, warn: false
  alias ThreatShield.Keys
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
    |> Asset.with_component()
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
    |> Repo.all()
  end

  def find_by_component(%User{id: user_id}, %Component{id: component_id, organisation_id: org_id}) do
    Asset.from()
    |> Asset.for_user(user_id)
    |> Asset.for_organisation(org_id)
    |> Asset.where_component(component_id)
    |> Asset.with_threats()
    |> Repo.all()
  end

  @doc """
  Returns one page of the assets of the organisation of the scope. `filters` is a keyword
  list of fields and values.
  """
  def list_page(%Scope{} = scope, filters, page, page_size) do
    scope
    |> scope_query(Asset.from())
    |> where(^filters)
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
  end

  def prepare_asset(component_id \\ nil) do
    %Asset{
      component_id: component_id,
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
  """
  def create_asset(
        %User{id: user_id},
        %Organisation{id: org_id} = organisation,
        attrs \\ %{},
        opts \\ []
      ) do
    changeset =
      %Asset{organisation: organisation}
      |> Asset.changeset(attrs)
      |> update_overall_criticality()

    Repo.transaction(fn ->
      Organisation.get(org_id)
      |> Organisation.for_user(user_id, :create_asset)
      |> Repo.one!()

      check_related_component_in_asset_changeset(changeset, org_id)

      Keys.insert_or_rollback(changeset, org_id, opts)
      |> Repo.reload!()
      |> Repo.preload(:component)
    end)
  end

  def update_asset(%User{id: user_id}, %Asset{id: asset_id} = asset, attrs) do
    Repo.transaction(fn ->
      %Asset{organisation_id: org_id, key: key} =
        Asset.get(asset_id)
        |> Asset.for_user(user_id, :edit_asset)
        |> Repo.one!()

      # The given asset can be older than a key that somebody else has set.
      changeset =
        %Asset{asset | key: key}
        |> Asset.changeset(attrs)
        |> update_overall_criticality()

      check_related_component_in_asset_changeset(changeset, org_id)

      Keys.update_or_rollback(changeset)
      |> Repo.reload!()
      |> Repo.preload(:component)
    end)
  end

  # An asset may only reference a component of its own organisation.
  defp check_related_component_in_asset_changeset(
         %{changes: %{component_id: component_id}},
         org_id
       )
       when not is_nil(component_id) do
    Component.get(component_id)
    |> Component.for_organisation(org_id)
    |> Repo.one!()
  end

  defp check_related_component_in_asset_changeset(_, _org_id), do: nil

  @doc """
  Creates an asset with the given name and description, and the next key, for the scope: for its
  organisation and, if the scope has one, for its component.
  """
  def add_asset_with_name_and_description(%Scope{} = scope, name, description) do
    attrs = %{
      name: name,
      description: description,
      component_id: scope.component && scope.component.id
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
