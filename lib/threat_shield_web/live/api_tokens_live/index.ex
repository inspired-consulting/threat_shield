defmodule ThreatShieldWeb.ApiTokensLive.Index do
  @moduledoc """
  Lists, creates, and revokes the API tokens of the current user.
  """
  use ThreatShieldWeb, :live_view

  alias ThreatShield.ApiTokens
  alias ThreatShield.ApiTokens.ApiToken
  alias ThreatShield.Organisations

  import ThreatShieldWeb.FormHelpers, only: [assign_form: 2]
  import ThreatShieldWeb.Helpers, only: [convert_date: 1]

  @impl true
  def mount(_params, _session, socket) do
    organisations = Organisations.list_organisations(socket.assigns.current_user)

    socket
    |> assign(:page_title, "API tokens")
    |> assign(:organisation_options, organisation_options(organisations))
    |> assign(:new_secret, nil)
    |> assign_tokens()
    |> assign_new_form()
    |> ok()
  end

  @impl true
  def handle_event("validate", %{"api_token" => params}, socket) do
    changeset = params |> ApiTokens.change_token() |> Map.put(:action, :validate)
    socket |> assign_form(changeset) |> noreply()
  end

  def handle_event("save", %{"api_token" => params}, socket) do
    case ApiTokens.create_token(socket.assigns.current_user, params) do
      {:ok, _token, secret} ->
        socket
        |> assign(:new_secret, secret)
        |> assign_tokens()
        |> assign_new_form()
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
    assign(socket, :tokens, ApiTokens.list_tokens(socket.assigns.current_user))
  end

  # The only organisation is selected already. With several, the user has to choose.
  defp assign_new_form(socket) do
    attrs =
      case socket.assigns.organisation_options do
        [{_name, id}] -> %{organisation_id: id}
        _ -> %{}
      end

    changeset = ApiTokens.change_token(attrs)
    # no error messages before the first input
    assign_form(socket, %{changeset | errors: [], valid?: true})
  end

  defp organisation_options(organisations) do
    organisations |> Enum.map(&{&1.name, &1.id}) |> Enum.sort()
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
