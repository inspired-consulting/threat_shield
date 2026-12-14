defmodule ThreatShieldWeb.Api.FallbackController do
  @moduledoc """
  Translates the errors of the API controllers into responses.
  """
  use ThreatShieldWeb, :controller

  import ThreatShieldWeb.Api.Response, only: [send_error: 4]

  alias ThreatShieldWeb.Api.Errors

  def call(conn, {:error, reason}) do
    {status, message, fields} = Errors.describe(reason)
    send_error(conn, status, message, fields)
  end
end
