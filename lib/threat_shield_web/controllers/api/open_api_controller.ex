defmodule ThreatShieldWeb.Api.OpenApiController do
  use ThreatShieldWeb, :controller

  def show(conn, _params), do: json(conn, ThreatShieldWeb.Api.OpenApi.document())
end
