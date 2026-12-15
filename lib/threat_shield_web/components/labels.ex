defmodule ThreatShieldWeb.Labels do
  use Phoenix.Component

  use ThreatShieldWeb, :verified_routes
  use Gettext, backend: ThreatShieldWeb.Gettext

  alias ThreatShield.Components.Component
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Threats.Threat
  alias ThreatShield.Risks.Risk
  alias ThreatShield.Mitigations.Mitigation

  @doc """
  The names of the linked components, or "-".
  """
  def component_label(%Risk{} = risk), do: component_label(risk.threat)
  def component_label(%Threat{components: components}), do: names(components)
  def component_label(%Asset{components: components}), do: names(components)
  def component_label(_), do: "-"

  @doc """
  The names of the linked assets, or "-".
  """
  def asset_label(%Risk{} = risk), do: asset_label(risk.threat)
  def asset_label(%Threat{assets: assets}), do: names(assets)
  def asset_label(_), do: "-"

  @doc """
  The names of the risks that a mitigation reduces, or "-".
  """
  def risk_label(%Mitigation{risks: risks}), do: names(risks)
  def risk_label(_), do: "-"

  defp names([_ | _] = entities),
    do: entities |> Enum.map(& &1.name) |> Enum.sort() |> Enum.join(", ")

  defp names(_none), do: "-"

  @doc """
  True if a threat, an asset, or a mitigation has no links. The lists mark it.
  """
  def not_linked?(%Threat{components: [], assets: []}), do: true
  def not_linked?(%Asset{components: []}), do: true
  def not_linked?(%Mitigation{risks: []}), do: true
  def not_linked?(_entity), do: false

  @doc """
  Says why a threat or an asset is in the list of a component, for example
  "Payment service (part)". `component` is the component of the page.
  """
  def origin_label(%{origins: origins}, %Component{id: id}) when is_list(origins) do
    Enum.map_join(origins, ", ", fn
      {:component, %Component{id: ^id}} -> dgettext("systems", "this component")
      {:component, c} -> dgettext("systems", "%{name} (part)", name: c.name)
      {:asset, a} -> dgettext("systems", "%{name} (asset)", name: a.name)
    end)
  end

  def origin_label(_entity, _component), do: nil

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
      in_treatment: dgettext("risks", "State:in_treatment"),
      closed: dgettext("risks", "State:closed")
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
