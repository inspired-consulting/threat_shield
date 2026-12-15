defmodule ThreatShieldWeb.Helpers do
  use Phoenix.VerifiedRoutes,
    endpoint: ThreatShieldWeb.Endpoint,
    router: ThreatShieldWeb.Router

  alias ThreatShield.Accounts.Organisation

  import Phoenix.Component
  alias ThreatShieldWeb.Endpoint

  alias ThreatShield.Risks.Risk
  alias ThreatShield.Mitigations.Mitigation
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

  @doc """
  The start of the paths of threats, assets, risks, and mitigations.
  """
  def get_path_prefix(assigns), do: "/organisations/#{assigns.organisation.id}"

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

  @doc """
  A number with up to two decimals, for example 0.25 or 12.
  """
  def format_decimal(nil), do: "-"
  def format_decimal(number) when is_integer(number), do: Integer.to_string(number)

  def format_decimal(number) when is_float(number) do
    rounded = Float.round(number, 2)

    if rounded == trunc(rounded),
      do: Integer.to_string(trunc(rounded)),
      else: Float.to_string(rounded)
  end

  @spec format_monetary_amount(nil | number(), any()) :: nonempty_binary()
  def format_monetary_amount(number, currency \\ "EUR")
  def format_monetary_amount(nil, _currency), do: "-"

  def format_monetary_amount(number, currency) do
    "#{format_number(number)} #{currency}"
  end

  # URLs

  def link_to(%Risk{id: risk_id, threat_id: threat_id}, %Organisation{id: org_id}) do
    ~p"/organisations/#{org_id}/threats/#{threat_id}/risks/#{risk_id}"
  end

  def link_to(%Risk{} = risk, %Scope{organisation: org}) do
    link_to(risk, org)
  end

  def link_to(%Threat{id: threat_id, organisation_id: org_id}) do
    ~p"/organisations/#{org_id}/threats/#{threat_id}"
  end

  def link_to(%Mitigation{id: id, organisation_id: org_id}) do
    ~p"/organisations/#{org_id}/mitigations/#{id}"
  end

  def link_to(%Asset{id: asset_id, organisation_id: org_id}) do
    ~p"/organisations/#{org_id}/assets/#{asset_id}"
  end

  def link_to(%Component{id: component_id, organisation_id: org_id}) do
    ~p"/organisations/#{org_id}/components/#{component_id}"
  end

  def link_to(%Organisation{id: org_id}) do
    ~p"/organisations/#{org_id}"
  end
end
