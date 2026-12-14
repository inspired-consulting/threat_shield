defmodule ThreatShieldWeb.FailedMailLiveTest do
  @moduledoc """
  Tests what the user sees when the mail service refuses a mail.
  """
  use ThreatShieldWeb.ConnCase

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest
  import ThreatShield.AccountsFixtures
  import ThreatShield.FailingMailAdapter

  alias ThreatShield.Accounts
  alias ThreatShield.Members.Invite
  alias ThreatShield.OrganisationsFixtures
  alias ThreatShield.Repo

  setup do
    use_failing_mail_adapter()
  end

  test "the registration creates the account and logs the user in", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/users/register")
    email = unique_user_email()
    form = form(view, "#registration_form", user: valid_user_attributes(email: email))

    log = capture_log([level: :error], fn -> render_submit(form) end)

    assert log =~ "Mail 'Confirmation instructions' could not be sent"
    assert log =~ "Forbidden"
    refute log =~ email

    conn = form |> follow_trigger_action(conn) |> get(~p"/organisations")
    assert html_response(conn, 200) =~ "Log out"
    assert Accounts.get_user_by_email(email)
  end

  test "the password reset page shows the same message as always", %{conn: conn} do
    user = user_fixture()
    {:ok, view, _html} = live(conn, ~p"/users/reset_password")

    log =
      capture_log(fn ->
        {:ok, conn} =
          view
          |> form("#reset_password_form", user: %{"email" => user.email})
          |> render_submit()
          |> follow_redirect(conn, ~p"/")

        assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "If your email is in our system"
        refute Phoenix.Flash.get(conn.assigns.flash, :error)
      end)

    assert log =~ "Mail 'Reset password instructions' could not be sent"
  end

  describe "logged in" do
    setup :register_and_log_in_user

    test "an invite is created, and the user sees the error", %{conn: conn, user: user} do
      organisation = OrganisationsFixtures.organisation_fixture(user)
      {:ok, view, _html} = live(conn, ~p"/organisations/#{organisation.id}/members/new")

      capture_log(fn ->
        view
        |> form("#invite-form", invite: %{email: "new@example.com"})
        |> render_submit()

        html = render(view)
        assert html =~ "The invite was created, but the email could not be sent."
        refute html =~ "Invite created successfully"
        assert html =~ "new@example.com"
      end)

      assert Repo.get_by!(Invite, email: "new@example.com")
    end

    test "the settings page shows the error for a new address", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/users/settings")

      capture_log(fn ->
        html =
          view
          |> form("#email_form", %{
            "current_password" => valid_user_password(),
            "user" => %{"email" => unique_user_email()}
          })
          |> render_submit()

        assert html =~ "The email to confirm your new address could not be sent."
        refute html =~ "has been sent to the new address"
      end)
    end
  end
end
