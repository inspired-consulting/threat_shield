defmodule ThreatShieldWeb.ScopeUrlBinding do
  @moduledoc """
  Creates the scope of a threat or an asset page, and the URLs of these pages. The paths of
  threats, assets, risks, and mitigations do not depend on a component.
  """

  alias ThreatShield.Scope

  alias ThreatShield.Accounts.User
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Threats.Threat

  use Phoenix.VerifiedRoutes,
    endpoint: ThreatShieldWeb.Endpoint,
    router: ThreatShieldWeb.Router,
    statics: ThreatShieldWeb.static_paths()

  def threat_scope(%User{} = user, %Threat{} = threat),
    do: Scope.for(user, threat.organisation, threat: threat)

  def asset_scope(%User{} = user, %Asset{} = asset),
    do: Scope.for(user, asset.organisation, asset: asset)

  def threat_scope_to_url(%Scope{organisation: org, threat: threat}),
    do: ~p"/organisations/#{org.id}/threats/#{threat.id}"

  def asset_scope_to_url(%Scope{organisation: org, asset: asset}),
    do: ~p"/organisations/#{org.id}/assets/#{asset.id}"

  def risk_scope_to_url(%Scope{organisation: org, threat: threat}, risk),
    do: ~p"/organisations/#{org.id}/threats/#{threat.id}/risks/#{risk.id}"
end
