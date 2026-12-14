defmodule ThreatShield.Threats do
  @moduledoc """
  The Threats context.
  """

  import Ecto.Query, warn: false

  alias ThreatShield.Keys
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
    |> Threat.with_component()
    |> Threat.with_asset()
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
    |> Threat.with_component()
    |> Threat.with_asset()
    |> Threat.with_organisation_and_risks()
    |> Threat.with_org_components()
    |> Threat.with_org_assets()
    |> Repo.all()
  end

  def find_by_component(%User{id: user_id}, %Component{id: component_id, organisation_id: org_id}) do
    Threat.from()
    |> Threat.for_user(user_id)
    |> Threat.where_organisation(org_id)
    |> Threat.where_component(component_id)
    |> Threat.with_component()
    |> Threat.with_asset()
    |> Repo.all()
  end

  def find_by_asset(%Asset{id: asset_id, organisation_id: org_id}) do
    Threat.from()
    |> Threat.where_organisation(org_id)
    |> Threat.where_asset(asset_id)
    |> Threat.with_component()
    |> Threat.with_asset()
    |> Repo.all()
  end

  @doc """
  Returns one page of the threats of the organisation of the scope. `filters` is a keyword
  list of fields and values.
  """
  def list_page(%Scope{} = scope, filters, page, page_size) do
    scope
    |> scope_query(Threat.from())
    |> where(^filters)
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
  end

  def count_all_threats(%Organisation{id: org_id}) do
    Threat.from()
    |> Threat.where_organisation(org_id)
    |> Repo.aggregate(:count, :id)
  end

  @doc """
  Creates a threat. With the option `auto_key: true`, it gets the next key if it has none.
  """
  def create_threat(
        %User{id: user_id},
        %Organisation{id: org_id} = organisation,
        attrs \\ %{},
        opts \\ []
      ) do
    changeset =
      %Threat{organisation: organisation}
      |> Threat.changeset(attrs)

    Repo.transaction(fn ->
      Organisation.get(org_id)
      |> Organisation.for_user(user_id, :create_threat)
      |> Repo.one!()

      check_related_entities_in_threat_changeset(changeset, org_id)

      Keys.insert_or_rollback(changeset, org_id, opts)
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
      component_id: scope.component && scope.component.id,
      asset_id: scope.asset && scope.asset.id
    }

    create_threat(scope.user, scope.organisation, attrs, auto_key: true)
  end

  def update_threat(%User{id: user_id}, %Threat{id: threat_id} = threat, attrs) do
    Repo.transaction(fn ->
      %Threat{organisation_id: org_id, key: key} =
        Threat.get(threat_id)
        |> Threat.for_user(user_id, :edit_threat)
        |> Repo.one!()

      # The given threat can be older than a key that somebody else has set.
      changeset = Threat.changeset(%Threat{threat | key: key}, attrs)

      check_related_entities_in_threat_changeset(changeset, org_id)

      Keys.update_or_rollback(changeset)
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

  # A threat may only reference a component and an asset of its own organisation.
  defp check_related_entities_in_threat_changeset(%Ecto.Changeset{changes: changes}, org_id) do
    case changes do
      %{component_id: component_id} when not is_nil(component_id) ->
        Component.get(component_id)
        |> Component.for_organisation(org_id)
        |> Repo.one!()

      _ ->
        nil
    end

    case changes do
      %{asset_id: asset_id} when not is_nil(asset_id) ->
        Asset.get(asset_id)
        |> Asset.for_organisation(org_id)
        |> Repo.one!()

      _ ->
        nil
    end
  end
end
