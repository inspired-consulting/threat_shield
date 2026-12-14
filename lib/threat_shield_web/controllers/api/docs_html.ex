defmodule ThreatShieldWeb.Api.DocsHTML do
  use ThreatShieldWeb, :html

  def show(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <title>ThreatShield API</title>
        <link rel="icon" type="image/png" sizes="32x32" href={~p"/favicon-32x32.png"} />
        <script defer src={~p"/assets/api_docs.js"}>
        </script>
      </head>
      <body>
        <div id="api-docs" data-url={~p"/api/v1/openapi.json"}></div>
        <noscript>
          {dgettext("api-tokens", "This page needs JavaScript.")}
          <a href={~p"/api/v1/openapi.json"}>
            {dgettext("api-tokens", "API description (OpenAPI)")}
          </a>
        </noscript>
      </body>
    </html>
    """
  end
end
