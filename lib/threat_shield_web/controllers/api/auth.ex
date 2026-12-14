defmodule ThreatShieldWeb.Api.Auth do
  @moduledoc """
  Plugs for the REST API: authentication with a token, the request limit, and read-only
  tokens.

  `authenticate/2` sets the assign `:scope` with the user, the organisation, and the
  current membership.
  """
  import Plug.Conn
  import ThreatShieldWeb.Api.Response, only: [send_error: 3]

  alias ThreatShield.ApiTokens

  def authenticate(conn, _opts) do
    with ["Bearer " <> secret] <- get_req_header(conn, "authorization"),
         {:ok, token, scope} <- ApiTokens.authenticate(String.trim(secret)) do
      conn
      |> assign(:api_token, token)
      |> assign(:scope, scope)
    else
      _ ->
        conn
        |> put_resp_header("www-authenticate", "Bearer")
        |> send_error(:unauthorized, "The API token is missing, invalid, or expired.")
    end
  end

  @doc """
  Limits the requests per token and minute. Each server instance counts on its own.
  """
  def limit_requests(conn, _opts) do
    limit = Application.fetch_env!(:threat_shield, :api_requests_per_minute)

    case ExRated.check_rate("api_token_#{conn.assigns.api_token.id}", 60_000, limit) do
      {:ok, _count} ->
        conn

      {:error, _limit} ->
        conn
        |> put_resp_header("retry-after", "60")
        |> send_error(:too_many_requests, "More than #{limit} requests per minute.")
    end
  end

  def check_write_access(%{method: method} = conn, _opts) when method in ["GET", "HEAD"], do: conn

  def check_write_access(%{assigns: %{api_token: %{read_only: true}}} = conn, _opts),
    do: send_error(conn, :forbidden, "The API token is read-only.")

  def check_write_access(conn, _opts), do: conn

  @doc """
  A change needs a JSON object as its body. Other content would be ignored silently.
  """
  def require_json_object(%{method: method} = conn, _opts) when method in ["POST", "PATCH"] do
    with [type | _] <- get_req_header(conn, "content-type"),
         {:ok, "application", "json", _params} <- Plug.Conn.Utils.content_type(type) do
      # Plug.Parsers puts any other JSON value under this key
      if Map.has_key?(conn.body_params, "_json"),
        do: send_error(conn, :bad_request, "The body must be a JSON object."),
        else: conn
    else
      _ ->
        send_error(
          conn,
          :unsupported_media_type,
          "The content type of the body must be application/json."
        )
    end
  end

  def require_json_object(conn, _opts), do: conn
end
