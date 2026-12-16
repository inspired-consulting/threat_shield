defmodule ThreatShieldWeb.RiskAcceptanceLiveTest do
  @moduledoc """
  Tests the acceptance of a risk on its page, and the limit on the risk scale page.
  """
  use ThreatShieldWeb.ConnCase

  import Phoenix.LiveViewTest
  import ThreatShield.AccountsFixtures
  import ThreatShield.MembersFixtures
  import ThreatShield.OrganisationsFixtures
  import ThreatShield.RisksFixtures
  import ThreatShield.ThreatsFixtures

  alias ThreatShield.Repo
  alias ThreatShield.Risks.Risk

  @acceptance %{"acceptance_reason" => "R", "accepted_until" => "2099-01-01"}

  setup :register_and_log_in_user

  setup %{user: user} do
    organisation = organisation_fixture(user)
    threat = threat_fixture(user, organisation)
    risk = risk_fixture(user, threat.id, %{likelihood: 2, impact: 3, status: :assessed})
    org_path = ~p"/organisations/#{organisation.id}"

    %{
      organisation: organisation,
      risk: risk,
      org_path: org_path,
      risk_path: "#{org_path}/threats/#{threat.id}/risks/#{risk.id}"
    }
  end

  test "the owner accepts and withdraws a risk", %{conn: conn, risk: risk, risk_path: path} do
    {:ok, view, _html} = live(conn, path)

    view |> element("#acceptance button", "Accept risk") |> render_click()

    html =
      view
      |> form("#accept-form", acceptance: %{acceptance_reason: "", accepted_until: ""})
      |> render_submit()

    assert html =~ "can&#39;t be blank"

    until = Date.add(Date.utc_today(), 30)

    view
    |> form("#accept-form",
      acceptance: %{acceptance_reason: "Too expensive", accepted_until: until}
    )
    |> render_submit()

    html = render(view)
    assert html =~ "Accepted by"
    assert html =~ "until #{until}"
    assert html =~ "Too expensive"
    assert %Risk{status: :closed, treatment: :accept} = Repo.get!(Risk, risk.id)

    view |> element("#acceptance button", "Withdraw acceptance") |> render_click()
    assert render(view) =~ "not accepted"
    assert %Risk{status: :assessed, accepted_at: nil} = Repo.get!(Risk, risk.id)
  end

  test "an editor and a viewer see the acceptance but cannot accept",
       %{conn: conn, organisation: organisation, risk: risk, risk_path: path} do
    for role <- [:editor, :viewer] do
      member = confirmed_user_fixture()
      membership_fixture(organisation, member, role)
      {:ok, view, _html} = conn |> log_in_user(member) |> live(path)

      refute has_element?(view, "#acceptance button")
      # A forged event is refused by the context, and the risk stays as it is.
      Process.flag(:trap_exit, true)
      catch_exit(render_hook(view, "accept", %{"acceptance" => @acceptance}))
      assert %Risk{status: :assessed, accepted_at: nil} = Repo.get!(Risk, risk.id)
    end
  end

  test "a high risk shows why it cannot be accepted",
       %{conn: conn, user: user, risk: risk, org_path: org_path} do
    high = risk_fixture(user, risk.threat_id, %{likelihood: 4, impact: 4})
    {:ok, view, _html} = live(conn, "#{org_path}/threats/#{risk.threat_id}/risks/#{high.id}")

    refute has_element?(view, "#acceptance button")
    assert render(view) =~ "Risks of the level high cannot be accepted"
  end

  test "the owner sets the highest level that may be accepted",
       %{conn: conn, organisation: organisation, org_path: org_path} do
    {:ok, view, _html} = live(conn, "#{org_path}/risk-scale")

    view
    |> form("#risk-scale-form", organisation: %{risk_scale: %{accept_up_to: "low"}})
    |> render_submit()

    scale = Repo.get!(ThreatShield.Accounts.Organisation, organisation.id).risk_scale
    assert scale.accept_up_to == :low
  end
end
