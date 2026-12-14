defmodule ThreatShieldWeb.ErrorJSON do
  @moduledoc """
  The JSON format of unexpected errors. It is the same as in `ThreatShieldWeb.Api.Response`.
  """

  def render(template, _assigns) do
    message = Phoenix.Controller.status_message_from_template(template)
    code = message |> String.downcase() |> String.replace(" ", "_")

    %{error: %{code: code, message: message}}
  end
end
