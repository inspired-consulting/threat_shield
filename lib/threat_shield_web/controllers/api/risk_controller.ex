defmodule ThreatShieldWeb.Api.RiskController do
  use ThreatShieldWeb, :controller

  import ThreatShieldWeb.Api.Params
  import ThreatShieldWeb.Api.Response

  alias ThreatShield.Risks
  alias ThreatShield.Risks.Risk
  alias ThreatShield.Threats

  action_fallback ThreatShieldWeb.Api.FallbackController

  def index(conn, _params) do
    with {:ok, filters, page, page_size} <-
           list_params(conn.query_params, threat_id: :id, status: Ecto.Enum.values(Risk, :status)) do
      send_page(conn, Risks.list_page(conn.assigns.scope, filters, page, page_size))
    end
  end

  def show(conn, %{"id" => id}) do
    with {:ok, risk} <- fetch(conn.assigns.scope, id, &Risks.fetch_risk/2) do
      send_entity(conn, risk)
    end
  end

  def create(conn, _params) do
    scope = conn.assigns.scope
    body = conn.body_params

    with :ok <- check_right(scope, :create_risk),
         {:ok, threat} <- fetch_parent(scope, body, "threat_id", &Threats.fetch_threat/2),
         {:ok, risk} <- Risks.create_risk(scope.user, threat.id, body) do
      send_entity(conn, risk, :created)
    end
  end

  def update(conn, %{"id" => id}) do
    scope = conn.assigns.scope
    body = conn.body_params

    with :ok <- check_right(scope, :edit_risk),
         {:ok, risk} <- fetch(scope, id, &Risks.fetch_risk/2),
         {:ok, risk} <- Risks.update_risk(scope.user, risk, body) do
      send_entity(conn, risk)
    end
  end
end
