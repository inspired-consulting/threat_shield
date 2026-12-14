defmodule ThreatShieldWeb.Helpers do
  use Phoenix.VerifiedRoutes,
    endpoint: ThreatShieldWeb.Endpoint,
    router: ThreatShieldWeb.Router

  alias ThreatShield.Accounts.Organisation

  import Phoenix.Component
  alias ThreatShieldWeb.Endpoint

  alias ThreatShield.Risks.Risk
  alias ThreatShield.Threats.Threat
  alias ThreatShield.Components.Component
  alias ThreatShield.Assets.Asset

  alias ThreatShield.Scope

  @moduledoc """
  Helpers are functions that can be used in your contexts.
  """

  def add_breadcrumbs(socket, url) do
    relevant_url_parts =
      %{
        "organisations" => :organisations,
        "assets" => :assets,
        "components" => :components,
        "threats" => :threats,
        "risks" => :risks,
        "mitigations" => :mitigations,
        "members" => :members
      }

    breadcrumbs =
      url
      |> String.replace_prefix(Endpoint.url(), "")
      |> String.split("/")
      |> Enum.map(fn key -> Map.get(relevant_url_parts, key) end)
      |> Enum.filter(&(!is_nil(&1)))

    assign(socket, :breadcrumbs, [:home | breadcrumbs])
  end

  def generate_token() do
    :crypto.strong_rand_bytes(128)
    |> Base.url_encode64(padding: false)
  end

  def get_path_prefix(assigns) do
    case assigns[:component] do
      nil -> "/organisations/#{assigns.organisation.id}"
      component -> "/organisations/#{assigns.organisation.id}/components/#{component.id}"
    end
  end

  # Time

  def convert_date(date) do
    Calendar.strftime(date, "%d.%m.%Y")
  end

  def format_datetime(datetime) do
    Calendar.strftime(datetime, "%Y-%m-%d - %H:%M:%S")
  end

  # Numbers

  def format_number(nil) do
    "-"
  end

  def format_number(number) do
    number
    |> round()
    |> Integer.to_string()
    # a dot before each group of three digits
    |> String.replace(~r/(?<=\d)(?=(\d{3})+$)/, ".")
  end

  @spec format_monetary_amount(nil | number(), any()) :: nonempty_binary()
  def format_monetary_amount(number, currency \\ "EUR")
  def format_monetary_amount(nil, _currency), do: "-"

  def format_monetary_amount(number, currency) do
    "#{format_number(number)} #{currency}"
  end

  # URLs

  def link_to(%Risk{id: risk_id, threat: %Threat{id: threat_id} = threat}, %Organisation{
        id: org_id
      }) do
    case {threat.component_id, threat.asset_id} do
      {nil, nil} ->
        ~p"/organisations/#{org_id}/threats/#{threat_id}/risks/#{risk_id}"

      {component_id, _} ->
        ~p"/organisations/#{org_id}/components/#{component_id}/threats/#{threat_id}/risks/#{risk_id}"
    end
  end

  def link_to(%Risk{id: risk_id, threat_id: threat_id}, %Organisation{id: org_id}) do
    ~p"/organisations/#{org_id}/threats/#{threat_id}/risks/#{risk_id}"
  end

  def link_to(%Risk{} = risk, %Scope{organisation: org}) do
    link_to(risk, org)
  end

  def link_to(%Threat{id: threat_id, organisation_id: org_id} = threat) do
    case {threat.component_id, threat.asset_id} do
      {nil, nil} ->
        ~p"/organisations/#{org_id}/threats/#{threat_id}"

      {component_id, nil} ->
        ~p"/organisations/#{org_id}/components/#{component_id}/threats/#{threat_id}"

      {nil, asset_id} ->
        ~p"/organisations/#{org_id}/assets/#{asset_id}/threats/#{threat_id}"

      {component_id, asset_id} ->
        ~p"/organisations/#{org_id}/components/#{component_id}/assets/#{asset_id}/threats/#{threat_id}"
    end
  end

  def link_to(%Asset{organisation_id: org_id} = asset) do
    case asset.component_id do
      nil -> ~p"/organisations/#{org_id}/assets/#{asset.id}"
      component_id -> ~p"/organisations/#{org_id}/components/#{component_id}/assets/#{asset.id}"
    end
  end

  def link_to(%Component{id: component_id, organisation_id: org_id}) do
    ~p"/organisations/#{org_id}/components/#{component_id}"
  end

  def link_to(%Organisation{id: org_id}) do
    ~p"/organisations/#{org_id}"
  end
end
