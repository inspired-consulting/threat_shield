defmodule ThreatShieldWeb.Api.MitigationController do
  use ThreatShieldWeb, :controller

  import ThreatShieldWeb.Api.Params
  import ThreatShieldWeb.Api.Response

  alias ThreatShield.Mitigations
  alias ThreatShield.Mitigations.Mitigation
  alias ThreatShield.Risks

  action_fallback ThreatShieldWeb.Api.FallbackController

  def index(conn, _params) do
    with {:ok, filters, page, page_size} <-
           list_params(conn.query_params,
             risk_id: :id,
             status: Ecto.Enum.values(Mitigation, :status)
           ) do
      send_page(conn, Mitigations.list_page(conn.assigns.scope, filters, page, page_size))
    end
  end

  def show(conn, %{"id" => id}) do
    with {:ok, mitigation} <- fetch(conn.assigns.scope, id, &Mitigations.fetch_mitigation/2) do
      send_entity(conn, mitigation)
    end
  end

  def create(conn, _params) do
    scope = conn.assigns.scope
    body = conn.body_params

    with :ok <- check_right(scope, :create_mitigation),
         {:ok, risk} <- fetch_parent(scope, body, "risk_id", &Risks.fetch_risk/2),
         {:ok, mitigation} <- Mitigations.create_mitigation(scope.user, risk, body) do
      send_entity(conn, mitigation, :created)
    end
  end

  def update(conn, %{"id" => id}) do
    scope = conn.assigns.scope
    body = conn.body_params

    with :ok <- check_right(scope, :edit_mitigation),
         {:ok, mitigation} <- fetch(scope, id, &Mitigations.fetch_mitigation/2),
         {:ok, mitigation} <- Mitigations.update_mitigation(scope.user, mitigation, body) do
      send_entity(conn, mitigation)
    end
  end
end
