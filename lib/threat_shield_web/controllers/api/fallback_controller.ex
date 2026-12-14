defmodule ThreatShieldWeb.Api.FallbackController do
  @moduledoc """
  Translates the errors of the API controllers into responses.
  """
  use ThreatShieldWeb, :controller

  import ThreatShieldWeb.Api.Response, only: [send_error: 3, send_error: 4]

  def call(conn, {:error, :not_found}),
    do: send_error(conn, :not_found, "The resource does not exist in this organisation.")

  def call(conn, {:error, :forbidden}),
    do: send_error(conn, :forbidden, "Your role does not allow this change.")

  def call(conn, {:error, {:bad_request, message}}), do: send_error(conn, :bad_request, message)

  def call(conn, {:error, {:invalid_reference, field}}),
    do: send_invalid(conn, %{field => ["does not exist in this organisation"]})

  def call(conn, {:error, %Ecto.Changeset{} = changeset}) do
    fields =
      Ecto.Changeset.traverse_errors(changeset, &ThreatShieldWeb.CoreComponents.translate_error/1)

    send_invalid(conn, fields)
  end

  defp send_invalid(conn, fields),
    do: send_error(conn, :unprocessable_entity, "Some fields are not valid.", fields)
end
