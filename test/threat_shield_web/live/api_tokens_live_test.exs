defmodule ThreatShieldWeb.ApiTokensLiveTest do
  use ThreatShieldWeb.ConnCase

  import Phoenix.LiveViewTest
  import ThreatShield.AccountsFixtures
  import ThreatShield.ApiTokensFixtures
  import ThreatShield.MembersFixtures
  import ThreatShield.OrganisationsFixtures

  alias ThreatShield.ApiTokens

  setup :register_and_log_in_user

  test "the user menu has a link to the page", %{conn: conn} do
    html = conn |> get(~p"/organisations") |> html_response(200)
    assert html =~ ~s(href="/users/api-tokens")
  end

  test "a viewer creates and revokes a token", %{conn: conn, user: user} do
    organisation = organisation_fixture(user_fixture(), %{name: "ACME"})
    membership_fixture(organisation, user, :viewer)

    {:ok, view, html} = live(conn, ~p"/users/api-tokens")
    refute html =~ "can&#39;t be blank"

    html = view |> form("#api-token-form", api_token: %{name: ""}) |> render_submit()
    assert html =~ "can&#39;t be blank"

    # the only organisation is selected already
    html =
      view
      |> form("#api-token-form",
        api_token: %{name: "Import", read_only: "false", valid_days: 365}
      )
      |> render_submit()

    assert html =~ "It is not shown again"
    assert [_, secret] = Regex.run(~r/(ts_[\w-]{40,})/, html)
    assert {:ok, %{read_only: false}, scope} = ApiTokens.authenticate(secret)
    assert scope.organisation.id == organisation.id

    html = view |> element("#api-tokens button", "Revoke") |> render_click()
    refute html =~ secret
    refute html =~ "Import"
    assert {:error, :unauthorized} = ApiTokens.authenticate(secret)
  end

  test "lists the tokens of all organisations, and the user chooses one for a new token",
       %{conn: conn, user: user} do
    first = organisation_fixture(user, %{name: "First"})
    second = organisation_fixture(user, %{name: "Second"})
    foreign = organisation_fixture(user_fixture(), %{name: "Foreign"})
    api_token_fixture(user, first, %{name: "Token 1"})

    {:ok, view, html} = live(conn, ~p"/users/api-tokens")
    assert html =~ "Token 1"
    refute html =~ "Foreign"

    html = view |> form("#api-token-form", api_token: %{name: "Token 2"}) |> render_submit()
    assert html =~ "can&#39;t be blank"

    # a manipulated request
    params = %{"name" => "Token 2", "organisation_id" => foreign.id}
    assert render_submit(view, "save", %{"api_token" => params}) =~ "is invalid"

    view
    |> form("#api-token-form", api_token: %{name: "Token 2", organisation_id: second.id})
    |> render_submit()

    table = view |> element("#api-tokens") |> render()
    for text <- ["Token 1", "First", "Token 2", "Second"], do: assert(table =~ text)
  end

  test "without an organisation, there is no form", %{conn: conn} do
    {:ok, view, html} = live(conn, ~p"/users/api-tokens")
    assert html =~ "You need an organisation"
    refute has_element?(view, "#api-token-form")
  end
end
