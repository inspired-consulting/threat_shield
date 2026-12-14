defmodule ThreatShieldWeb.Api.ThreatController do
  use ThreatShieldWeb, :controller

  import ThreatShieldWeb.Api.Params
  import ThreatShieldWeb.Api.Response

  alias ThreatShield.Assets
  alias ThreatShield.Systems
  alias ThreatShield.Threats

  action_fallback ThreatShieldWeb.Api.FallbackController

  def index(conn, _params) do
    with {:ok, filters, page, page_size} <-
           list_params(conn.query_params, system_id: :id, asset_id: :id) do
      send_page(conn, Threats.list_page(conn.assigns.scope, filters, page, page_size))
    end
  end

  def show(conn, %{"id" => id}) do
    with {:ok, threat} <- fetch(conn.assigns.scope, id, &Threats.fetch_threat/2) do
      send_entity(conn, threat)
    end
  end

  def create(conn, _params) do
    scope = conn.assigns.scope
    body = conn.body_params

    with :ok <- check_right(scope, :create_threat),
         {:ok, _system} <- fetch_reference(scope, body, "system_id", &Systems.fetch_system/2),
         {:ok, _asset} <- fetch_reference(scope, body, "asset_id", &Assets.fetch_asset/2),
         {:ok, threat} <- Threats.create_threat(scope.user, scope.organisation, body) do
      send_entity(conn, threat, :created)
    end
  end

  def update(conn, %{"id" => id}) do
    scope = conn.assigns.scope
    body = conn.body_params

    with :ok <- check_right(scope, :edit_threat),
         {:ok, threat} <- fetch(scope, id, &Threats.fetch_threat/2),
         {:ok, _system} <- fetch_reference(scope, body, "system_id", &Systems.fetch_system/2),
         {:ok, _asset} <- fetch_reference(scope, body, "asset_id", &Assets.fetch_asset/2),
         {:ok, threat} <- Threats.update_threat(scope.user, threat, body) do
      send_entity(conn, threat)
    end
  end
end
