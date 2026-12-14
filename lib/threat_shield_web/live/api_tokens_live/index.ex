defmodule ThreatShieldWeb.ApiTokensLive.Index do
  @moduledoc """
  Lists, creates, and revokes the API tokens of the current user for an organisation.
  """
  use ThreatShieldWeb, :live_view

  alias ThreatShield.ApiTokens
  alias ThreatShield.ApiTokens.ApiToken
  alias ThreatShield.Organisations

  import ThreatShieldWeb.FormHelpers, only: [assign_form: 2]
  import ThreatShieldWeb.Helpers, only: [add_breadcrumbs: 2, convert_date: 1]

  @impl true
  def mount(%{"org_id" => org_id}, _session, socket) do
    organisation = Organisations.get_organisation!(socket.assigns.current_user, org_id)

    socket
    |> assign(:page_title, "API tokens")
    |> assign(:organisation, organisation)
    |> assign(:new_secret, nil)
    |> assign_tokens()
    |> assign_form(ApiTokens.change_token())
    |> ok()
  end

  @impl true
  def handle_params(_params, url, socket) do
    socket |> add_breadcrumbs(url) |> noreply()
  end

  @impl true
  def handle_event("validate", %{"api_token" => params}, socket) do
    changeset = params |> ApiTokens.change_token() |> Map.put(:action, :validate)
    socket |> assign_form(changeset) |> noreply()
  end

  def handle_event("save", %{"api_token" => params}, socket) do
    %{current_user: user, organisation: organisation} = socket.assigns

    case ApiTokens.create_token(user, organisation, params) do
      {:ok, _token, secret} ->
        socket
        |> assign(:new_secret, secret)
        |> assign_tokens()
        |> assign_form(ApiTokens.change_token())
        |> noreply()

      {:error, changeset} ->
        socket |> assign_form(changeset) |> noreply()
    end
  end

  def handle_event("revoke", %{"token_id" => id}, socket) do
    # A second click on a token that is gone already needs no message.
    _ = ApiTokens.revoke_token(socket.assigns.current_user, id)

    socket |> assign(:new_secret, nil) |> assign_tokens() |> noreply()
  end

  defp assign_tokens(socket) do
    %{current_user: user, organisation: organisation} = socket.assigns
    assign(socket, :tokens, ApiTokens.list_tokens(user, organisation))
  end

  defp expired?(%ApiToken{expires_at: expires_at}),
    do: DateTime.compare(expires_at, DateTime.utc_now()) != :gt

  defp access_options() do
    [
      {dgettext("api-tokens", "Read only"), true},
      {dgettext("api-tokens", "Read and write"), false}
    ]
  end

  defp access_label(read_only) do
    {label, _} = List.keyfind(access_options(), read_only, 1)
    label
  end

  defp validity_options() do
    for days <- ApiToken.validity_in_days() do
      {dgettext("api-tokens", "%{days} days", days: days), days}
    end
  end
end
