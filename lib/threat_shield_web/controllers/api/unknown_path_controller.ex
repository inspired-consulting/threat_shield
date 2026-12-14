defmodule ThreatShieldWeb.Api.UnknownPathController do
  @moduledoc """
  Answers all API requests to a path or with a method that does not exist.
  """
  use ThreatShieldWeb, :controller

  import ThreatShieldWeb.Api.Response, only: [send_error: 3]

  def show(conn, _params),
    do: send_error(conn, :not_found, "This path or method does not exist.")
end
