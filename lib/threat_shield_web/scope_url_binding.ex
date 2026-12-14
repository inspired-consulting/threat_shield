defmodule ThreatShieldWeb.ScopeUrlBinding do
  @moduledoc """
  Can read the Scope from an URL and create a URL from a Scope.
  """

  alias ThreatShield.Scope

  alias ThreatShield.Accounts.User
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Threats.Threat

  use Phoenix.VerifiedRoutes,
    endpoint: ThreatShieldWeb.Endpoint,
    router: ThreatShieldWeb.Router,
    statics: ThreatShieldWeb.static_paths()

  def threat_scope_from_params(%User{} = user, %Threat{} = threat, params) when is_map(params) do
    component = if Map.has_key?(params, "component_id"), do: threat.component, else: nil
    asset = if Map.has_key?(params, "asset_id"), do: threat.asset, else: nil

    Scope.for(user, threat.organisation,
      threat: threat,
      component: component,
      asset: asset
    )
  end

  def asset_scope_from_params(%User{} = user, %Asset{} = asset, params) when is_map(params) do
    component = if Map.has_key?(params, "component_id"), do: asset.component, else: nil

    Scope.for(user, asset.organisation,
      component: component,
      asset: asset
    )
  end

  def threat_scope_to_url(%Scope{threat: threat} = scope) do
    if is_nil(scope.component) do
      ~p"/organisations/#{threat.organisation.id}/threats/#{threat.id}"
    else
      ~p"/organisations/#{threat.organisation.id}/components/#{scope.component.id}/threats/#{threat.id}"
    end
  end

  def asset_scope_to_url(%Scope{asset: asset} = scope) do
    if is_nil(scope.component) do
      ~p"/organisations/#{asset.organisation.id}/assets/#{asset.id}"
    else
      ~p"/organisations/#{asset.organisation.id}/components/#{scope.component.id}/assets/#{asset.id}"
    end
  end

  def risk_scope_to_url(%Scope{organisation: org, threat: threat} = scope, risk) do
    if is_nil(scope.component) do
      ~p"/organisations/#{org.id}/threats/#{threat.id}/risks/#{risk.id}"
    else
      ~p"/organisations/#{org.id}/components/#{scope.component.id}/threats/#{threat.id}/risks/#{risk.id}"
    end
  end
end
