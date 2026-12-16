defmodule ThreatShieldWeb.Api.EntityJSON do
  @moduledoc """
  The JSON format of the entities. Keep it in line with `ThreatShieldWeb.Api.OpenApi`;
  a test compares both.
  """

  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Links
  alias ThreatShield.Mitigations.Mitigation
  alias ThreatShield.Owner
  alias ThreatShield.Page
  alias ThreatShield.Risks.{Risk, RiskScale}
  alias ThreatShield.Components.Component
  alias ThreatShield.Threats.Threat

  @base ~w(id key name description)a

  def data(%Organisation{} = organisation),
    do: fields(organisation, ~w(id name location attributes)a)

  def data(%Component{} = component),
    do: fields(component, @base ++ ~w(parent_id kind stereotype attributes)a)

  def data(%Asset{} = asset) do
    asset
    |> fields(
      @base ++
        ~w(confidentiality integrity availability classification owner_member_id owner_text
           last_review next_review)a
    )
    |> Map.put(:protection_need, Asset.protection_need(asset))
    |> Map.put(:owner_name, Owner.label(asset))
    |> Map.put(:component_ids, Links.ids(asset.components))
  end

  def data(%Threat{} = threat) do
    threat
    |> fields(@base)
    |> Map.put(:component_ids, Links.ids(threat.components))
    |> Map.put(:asset_ids, Links.ids(threat.assets))
  end

  # The organisation must be loaded for its risk scale.
  def data(%Risk{organisation: %Organisation{} = organisation} = risk) do
    scale = RiskScale.of(organisation)

    risk
    |> fields(
      @base ++
        ~w(threat_id status treatment likelihood impact target_likelihood target_impact
           rating_reason cost_per_event events_per_year owner_member_id owner_text
           last_review next_review accepted_by accepted_at acceptance_reason accepted_until)a
    )
    |> Map.merge(%{
      score: Risk.score(risk),
      level: Risk.level(risk, scale),
      target_score: Risk.score(risk, :target),
      target_level: Risk.level(risk, scale, :target),
      owner_name: Owner.label(risk)
    })
  end

  def data(%Mitigation{} = mitigation) do
    mitigation
    |> fields(
      @base ++
        ~w(status due_date issue_link implementation_date implementation_notes
           verification_date verification_method verification_result owner_member_id
           owner_text)a
    )
    |> Map.put(:risk_ids, Links.ids(mitigation.risks))
    |> Map.put(:owner_name, Owner.label(mitigation))
  end

  @doc """
  The organisation with its members, as `{name, membership id}` from `ThreatShield.Owner.options/2`.
  """
  def organisation(%Organisation{} = organisation, members) do
    organisation
    |> data()
    |> Map.put(:members, for({name, id} <- members, do: %{id: id, name: name}))
    |> Map.put(:risk_scale, RiskScale.to_map(RiskScale.of(organisation)))
  end

  def page(%Page{} = page) do
    %{
      data: Enum.map(page.entries, &data/1),
      page: page.page,
      page_size: page.page_size,
      total: page.total
    }
  end

  defp fields(entity, names) do
    entity
    |> Map.take(names)
    |> Map.put(:created_at, utc(entity.inserted_at))
    |> Map.put(:updated_at, utc(entity.updated_at))
  end

  # The database columns have no time zone, the values are in UTC.
  defp utc(%NaiveDateTime{} = time), do: DateTime.from_naive!(time, "Etc/UTC")
  defp utc(%DateTime{} = time), do: time
end
