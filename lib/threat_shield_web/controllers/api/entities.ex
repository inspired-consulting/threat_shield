defmodule ThreatShieldWeb.Api.Entities do
  @moduledoc """
  The operations of the REST API and the MCP endpoint on the entities of an organisation.

  `kind` is one of `kinds/0`. The parameters are maps with string keys, as clients send
  them. Errors are explained by `ThreatShieldWeb.Api.Errors`.
  """

  import ThreatShieldWeb.Api.Params

  alias ThreatShield.Assets
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Mitigations
  alias ThreatShield.Mitigations.Mitigation
  alias ThreatShield.Risks
  alias ThreatShield.Risks.Risk
  alias ThreatShield.Scope
  alias ThreatShield.Components
  alias ThreatShield.Threats

  @kinds [:component, :asset, :threat, :risk, :mitigation]

  def kinds(), do: @kinds

  @doc """
  The allowed filters of `list/3`: the name, and `:id`, `:key`, `:boolean`, or the list of allowed values.
  """
  def filters(kind), do: [{:key, :key} | special_filters(kind)]

  defp special_filters(:component), do: [parent_id: :id, system: :boolean]

  defp special_filters(:asset),
    do: [component_id: :id, classification: Asset.classifications(), owner_member_id: :id]

  defp special_filters(:threat), do: [component_id: :id, asset_id: :id]

  defp special_filters(:risk),
    do: [
      threat_id: :id,
      status: Risk.statuses(),
      treatment: Risk.treatments(),
      owner_member_id: :id
    ]

  defp special_filters(:mitigation),
    do: [risk_id: :id, status: Mitigation.statuses(), owner_member_id: :id]

  @doc """
  The right that is needed to create, update, or delete an entity.
  """
  def right(:create, :component), do: :create_component
  def right(:create, :asset), do: :create_asset
  def right(:create, :threat), do: :create_threat
  def right(:create, :risk), do: :create_risk
  def right(:create, :mitigation), do: :create_mitigation
  def right(:update, :component), do: :edit_component
  def right(:update, :asset), do: :edit_asset
  def right(:update, :threat), do: :edit_threat
  def right(:update, :risk), do: :edit_risk
  def right(:update, :mitigation), do: :edit_mitigation
  def right(:delete, :component), do: :delete_component
  def right(:delete, :asset), do: :delete_asset
  def right(:delete, :threat), do: :delete_threat
  def right(:delete, :risk), do: :delete_risk
  def right(:delete, :mitigation), do: :delete_mitigation

  @doc """
  Returns `{:ok, page}` with a `ThreatShield.Page`.
  """
  def list(%Scope{} = scope, kind, params) do
    with {:ok, filters, page, page_size} <- list_params(params, filters(kind)) do
      {:ok, list_page(kind, scope, filters, page, page_size)}
    end
  end

  defp list_page(:component, scope, filters, page, size),
    do: Components.list_page(scope, filters, page, size)

  defp list_page(:asset, scope, filters, page, size),
    do: Assets.list_page(scope, filters, page, size)

  defp list_page(:threat, scope, filters, page, size),
    do: Threats.list_page(scope, filters, page, size)

  defp list_page(:risk, scope, filters, page, size),
    do: Risks.list_page(scope, filters, page, size)

  defp list_page(:mitigation, scope, filters, page, size),
    do: Mitigations.list_page(scope, filters, page, size)

  def get(%Scope{} = scope, :component, id), do: fetch(scope, id, &Components.fetch_component/2)
  def get(%Scope{} = scope, :asset, id), do: fetch(scope, id, &Assets.fetch_asset/2)
  def get(%Scope{} = scope, :threat, id), do: fetch(scope, id, &Threats.fetch_threat/2)
  def get(%Scope{} = scope, :risk, id), do: fetch(scope, id, &Risks.fetch_risk/2)

  def get(%Scope{} = scope, :mitigation, id),
    do: fetch(scope, id, &Mitigations.fetch_mitigation/2)

  def create(%Scope{} = scope, kind, params) do
    with :ok <- check_right(scope, right(:create, kind)), do: do_create(kind, scope, params)
  end

  defp do_create(:component, scope, params) do
    with :ok <- check_references(:component, scope, params),
         do: Components.create_component(scope.user, scope.organisation, params)
  end

  # The contexts check the linked components and assets.
  defp do_create(:asset, scope, params),
    do: Assets.create_asset(scope.user, scope.organisation, params)

  defp do_create(:threat, scope, params),
    do: Threats.create_threat(scope.user, scope.organisation, params)

  defp do_create(:risk, scope, params) do
    with {:ok, threat} <- fetch_parent(scope, params, "threat_id", &Threats.fetch_threat/2),
         do: Risks.create_risk(scope.user, threat.id, params)
  end

  defp do_create(:mitigation, scope, params),
    do: Mitigations.create_mitigation(scope.user, scope.organisation, params)

  def update(%Scope{} = scope, kind, id, params) do
    with :ok <- check_right(scope, right(:update, kind)),
         {:ok, entity} <- get(scope, kind, id),
         :ok <- check_references(kind, scope, params) do
      do_update(kind, scope.user, entity, params)
    end
  end

  defp do_update(:component, user, component, params),
    do: Components.update_component(user, component, params)

  defp do_update(:asset, user, asset, params), do: Assets.update_asset(user, asset, params)
  defp do_update(:threat, user, threat, params), do: Threats.update_threat(user, threat, params)
  defp do_update(:risk, user, risk, params), do: Risks.update_risk(user, risk, params)

  defp do_update(:mitigation, user, mitigation, params),
    do: Mitigations.update_mitigation(user, mitigation, params)

  @doc """
  Deletes one entity. Returns `{:ok, entity}` with the entity as it was before.

  The database deletes what depends on it: the parts of a component and the risks of a
  threat. Of the other entities only the links are removed, see `docs/specs/data-model.md`.
  """
  def delete(%Scope{} = scope, kind, id) do
    # `get/3` limits the entity to the organisation of the token. The functions of the
    # contexts would find it in every organisation of the user.
    with :ok <- check_right(scope, right(:delete, kind)),
         {:ok, entity} <- get(scope, kind, id) do
      case do_delete(kind, scope.user, entity.id) do
        {1, _} -> {:ok, entity}
        # deleted in the meantime, or the role changed
        _ -> {:error, :not_found}
      end
    end
  end

  defp do_delete(:component, user, id), do: Components.delete_component_by_id!(user, id)
  defp do_delete(:asset, user, id), do: Assets.delete_asset_by_id(user, id)
  defp do_delete(:risk, user, id), do: Risks.delete_risk_by_id!(user, id)
  defp do_delete(:mitigation, user, id), do: Mitigations.delete_mitigation_by_id!(user, id)

  defp do_delete(:threat, user, id) do
    case Threats.delete_threat_by_id(user, id) do
      {:ok, count} -> {count, nil}
      {:error, _} -> {0, nil}
    end
  end

  defp check_references(:component, scope, params) do
    with {:ok, _} <- fetch_reference(scope, params, "parent_id", &Components.fetch_component/2),
         do: :ok
  end

  # The threat of a risk cannot be changed. The contexts check the links and the owner.
  defp check_references(_kind, _scope, _params), do: :ok
end
