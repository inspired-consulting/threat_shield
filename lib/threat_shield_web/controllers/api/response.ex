defmodule ThreatShieldWeb.Api.Response do
  @moduledoc """
  The responses of the REST API. See `docs/specs/rest-api.md` for the format.
  """
  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  alias ThreatShield.Page
  alias ThreatShieldWeb.Api.EntityJSON

  def send_entity(conn, entity, status \\ :ok) do
    conn |> put_status(status) |> json(%{data: EntityJSON.data(entity)})
  end

  def send_page(conn, %Page{} = page) do
    json(conn, %{
      data: Enum.map(page.entries, &EntityJSON.data/1),
      page: page.page,
      page_size: page.page_size,
      total: page.total
    })
  end

  @doc """
  Sends an error and stops the pipeline. The status is also the code of the error.
  """
  def send_error(conn, status, message, fields \\ nil) when is_atom(status) do
    error = %{code: status, message: message}
    error = if fields, do: Map.put(error, :fields, fields), else: error

    conn |> put_status(status) |> json(%{error: error}) |> halt()
  end
end
