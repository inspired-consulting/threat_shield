defmodule ThreatShieldWeb.Api.Errors do
  @moduledoc """
  Explains the errors of `ThreatShieldWeb.Api.Entities` to clients.
  """

  @doc """
  Returns the HTTP status, a message, and the messages for each field or `nil`.
  """
  def describe(:not_found),
    do: {:not_found, "The resource does not exist in this organisation.", nil}

  def describe(:forbidden), do: {:forbidden, "Your role does not allow this change.", nil}
  def describe({:bad_request, message}), do: {:bad_request, message, nil}

  def describe({:invalid_reference, field}),
    do: invalid(%{field => ["does not exist in this organisation"]})

  def describe(%Ecto.Changeset{} = changeset) do
    changeset
    |> Ecto.Changeset.traverse_errors(&ThreatShieldWeb.CoreComponents.translate_error/1)
    |> invalid()
  end

  defp invalid(fields), do: {:unprocessable_entity, "Some fields are not valid.", fields}
end
