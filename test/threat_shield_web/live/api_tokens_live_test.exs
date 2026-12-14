defmodule ThreatShieldWeb.ApiTokensLiveTest do
  use ThreatShieldWeb.ConnCase

  import Phoenix.LiveViewTest
  import ThreatShield.AccountsFixtures
  import ThreatShield.MembersFixtures
  import ThreatShield.OrganisationsFixtures

  alias ThreatShield.ApiTokens

  setup :register_and_log_in_user

  test "a viewer creates and revokes a token", %{conn: conn, user: user} do
    organisation = organisation_fixture(user_fixture())
    membership_fixture(organisation, user, :viewer)

    {:ok, view, _html} = live(conn, ~p"/organisations/#{organisation.id}")

    {:ok, view, _html} =
      view
      |> element("a", "API tokens")
      |> render_click()
      |> follow_redirect(conn, ~p"/organisations/#{organisation}/api-tokens")

    html = view |> form("#api-token-form", api_token: %{name: ""}) |> render_submit()
    assert html =~ "can&#39;t be blank"

    html =
      view
      |> form("#api-token-form",
        api_token: %{name: "Import", read_only: "false", valid_days: 365}
      )
      |> render_submit()

    assert html =~ "It is not shown again"
    assert [_, secret] = Regex.run(~r/(ts_[\w-]{40,})/, html)
    assert {:ok, %{read_only: false}, _scope} = ApiTokens.authenticate(secret)

    html = view |> element("#api-tokens button", "Revoke") |> render_click()
    refute html =~ secret
    refute html =~ "Import"
    assert {:error, :unauthorized} = ApiTokens.authenticate(secret)
  end

  test "the page of another organisation does not exist", %{conn: conn} do
    organisation = organisation_fixture(user_fixture())

    assert_raise Ecto.NoResultsError, fn ->
      live(conn, ~p"/organisations/#{organisation.id}/api-tokens")
    end
  end
end
