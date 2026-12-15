defmodule ThreatShieldWeb.Api.EntityController do
  @moduledoc """
  The actions for all kinds of entities. The router sets the kind in the assign `:kind`.
  """
  use ThreatShieldWeb, :controller

  import ThreatShieldWeb.Api.Response

  alias ThreatShieldWeb.Api.Entities

  action_fallback ThreatShieldWeb.Api.FallbackController

  def index(%{assigns: %{scope: scope, kind: kind}} = conn, _params) do
    with {:ok, page} <- Entities.list(scope, kind, conn.query_params), do: send_page(conn, page)
  end

  def show(%{assigns: %{scope: scope, kind: kind}} = conn, %{"id" => id}) do
    with {:ok, entity} <- Entities.get(scope, kind, id), do: send_entity(conn, entity)
  end

  def create(%{assigns: %{scope: scope, kind: kind}} = conn, _params) do
    with {:ok, entity} <- Entities.create(scope, kind, conn.body_params),
         do: send_entity(conn, entity, :created)
  end

  def update(%{assigns: %{scope: scope, kind: kind}} = conn, %{"id" => id}) do
    with {:ok, entity} <- Entities.update(scope, kind, id, conn.body_params),
         do: send_entity(conn, entity)
  end

  def delete(%{assigns: %{scope: scope, kind: kind}} = conn, %{"id" => id}) do
    with {:ok, _entity} <- Entities.delete(scope, kind, id), do: send_resp(conn, :no_content, "")
  end
end
