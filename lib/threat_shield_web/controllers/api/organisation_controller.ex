defmodule ThreatShieldWeb.Api.OrganisationController do
  use ThreatShieldWeb, :controller

  import ThreatShieldWeb.Api.Response

  def show(conn, _params), do: send_entity(conn, conn.assigns.scope.organisation)
end
