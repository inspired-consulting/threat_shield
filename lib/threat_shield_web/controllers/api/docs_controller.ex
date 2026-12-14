defmodule ThreatShieldWeb.Api.DocsController do
  @moduledoc """
  The documentation of the REST API for people, shown with Scalar.

  Users enter their API token on this page. The Content-Security-Policy therefore allows
  scripts and requests only for the own server.
  """
  use ThreatShieldWeb, :controller

  @content_security_policy Enum.join(
                             [
                               "default-src 'none'",
                               "script-src 'self'",
                               "style-src 'self' 'unsafe-inline'",
                               "img-src 'self' data:",
                               "font-src 'self' data:",
                               "connect-src 'self'",
                               "base-uri 'none'",
                               "form-action 'none'",
                               "frame-ancestors 'none'"
                             ],
                             "; "
                           )

  plug :put_root_layout, false
  plug :put_layout, false

  plug :put_secure_browser_headers, %{"content-security-policy" => @content_security_policy}

  def show(conn, _params), do: render(conn, :show)
end
