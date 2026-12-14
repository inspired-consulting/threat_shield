defmodule ThreatShieldWeb.Labels do
  use Phoenix.Component

  use ThreatShieldWeb, :verified_routes
  use Gettext, backend: ThreatShieldWeb.Gettext

  alias ThreatShield.Components.Component
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Threats.Threat
  alias ThreatShield.Risks.Risk

  def component_label(%Risk{} = risk) do
    component_label(risk.threat)
  end

  def component_label(%Threat{} = threat) do
    component_label(threat.component)
  end

  def component_label(%Asset{} = asset) do
    component_label(asset.component)
  end

  def component_label(%Component{} = component), do: component.name

  def component_label(_), do: "-"

  def asset_label(%Risk{} = risk) do
    asset_label(risk.threat)
  end

  def asset_label(%Threat{} = threat) do
    asset_label(threat.asset)
  end

  def asset_label(%Asset{} = asset) do
    asset.name
  end

  def asset_label(_), do: "-"

  def risk_status_label(status) when is_binary(status),
    do: risk_status_label(String.to_existing_atom(status))

  def risk_status_label(status) when is_atom(status) do
    available_risk_states()
    |> find_by_key(status)
  end

  def risk_status_label(status), do: status

  def mitigation_status_label(status) when is_binary(status),
    do: mitigation_status_label(String.to_existing_atom(status))

  def mitigation_status_label(status) when is_atom(status) do
    available_mitigation_states()
    |> find_by_key(status)
  end

  def mitigation_status_label(status), do: status

  def role_label(role) when is_binary(role),
    do: role_label(String.to_existing_atom(role))

  def role_label(role) when is_atom(role) do
    case role do
      :owner -> dgettext("members", "Role:owner")
      :editor -> dgettext("members", "Role:editor")
      :viewer -> dgettext("members", "Role:viewer")
    end
  end

  def available_risk_states() do
    [
      identified: dgettext("risks", "State:identified"),
      assessed: dgettext("risks", "State:assessed"),
      mitigated: dgettext("risks", "State:mitigated"),
      accepted: dgettext("risks", "State:accepted")
    ]
  end

  def available_mitigation_states() do
    [
      open: dgettext("mitigations", "State:open"),
      in_progress: dgettext("mitigations", "State:in_progress"),
      implemented: dgettext("mitigations", "State:implemented"),
      verified: dgettext("mitigations", "State:verified"),
      failed: dgettext("mitigations", "State:failed"),
      deferred: dgettext("mitigations", "State:deferred"),
      obsolete: dgettext("mitigations", "State:obsolete")
    ]
  end

  defp find_by_key(list, key) do
    Enum.find(list, fn {k, _} -> k == key end)
    |> case do
      {_key, label} -> label
      _ -> key
    end
  end
end
