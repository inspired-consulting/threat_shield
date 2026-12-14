defmodule ThreatShieldWeb.Api.AssetController do
  use ThreatShieldWeb, :controller

  import ThreatShieldWeb.Api.Params
  import ThreatShieldWeb.Api.Response

  alias ThreatShield.Assets
  alias ThreatShield.Systems

  action_fallback ThreatShieldWeb.Api.FallbackController

  def index(conn, _params) do
    with {:ok, filters, page, page_size} <- list_params(conn.query_params, system_id: :id) do
      send_page(conn, Assets.list_page(conn.assigns.scope, filters, page, page_size))
    end
  end

  def show(conn, %{"id" => id}) do
    with {:ok, asset} <- fetch(conn.assigns.scope, id, &Assets.fetch_asset/2) do
      send_entity(conn, asset)
    end
  end

  def create(conn, _params) do
    scope = conn.assigns.scope
    body = conn.body_params

    with :ok <- check_right(scope, :create_asset),
         {:ok, _system} <- fetch_reference(scope, body, "system_id", &Systems.fetch_system/2),
         {:ok, asset} <- Assets.create_asset(scope.user, scope.organisation, body) do
      send_entity(conn, asset, :created)
    end
  end

  def update(conn, %{"id" => id}) do
    scope = conn.assigns.scope
    body = conn.body_params

    with :ok <- check_right(scope, :edit_asset),
         {:ok, asset} <- fetch(scope, id, &Assets.fetch_asset/2),
         {:ok, _system} <- fetch_reference(scope, body, "system_id", &Systems.fetch_system/2),
         {:ok, asset} <- Assets.update_asset(scope.user, asset, body) do
      send_entity(conn, asset)
    end
  end
end
