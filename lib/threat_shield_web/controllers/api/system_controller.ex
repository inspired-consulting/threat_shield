defmodule ThreatShieldWeb.Api.SystemController do
  use ThreatShieldWeb, :controller

  import ThreatShieldWeb.Api.Params
  import ThreatShieldWeb.Api.Response

  alias ThreatShield.Systems

  action_fallback ThreatShieldWeb.Api.FallbackController

  def index(conn, _params) do
    with {:ok, filters, page, page_size} <- list_params(conn.query_params, []) do
      send_page(conn, Systems.list_page(conn.assigns.scope, filters, page, page_size))
    end
  end

  def show(conn, %{"id" => id}) do
    with {:ok, system} <- fetch(conn.assigns.scope, id, &Systems.fetch_system/2) do
      send_entity(conn, system)
    end
  end

  def create(conn, _params) do
    scope = conn.assigns.scope
    body = conn.body_params

    with :ok <- check_right(scope, :create_system),
         {:ok, system} <- Systems.create_system(scope.user, scope.organisation, body) do
      send_entity(conn, system, :created)
    end
  end

  def update(conn, %{"id" => id}) do
    scope = conn.assigns.scope
    body = conn.body_params

    with :ok <- check_right(scope, :edit_system),
         {:ok, system} <- fetch(scope, id, &Systems.fetch_system/2),
         {:ok, system} <- Systems.update_system(scope.user, system, body) do
      send_entity(conn, system)
    end
  end
end
