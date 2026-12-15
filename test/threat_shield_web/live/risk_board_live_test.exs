defmodule ThreatShieldWeb.RiskBoardLiveTest do
  @moduledoc """
  Tests the risk board, the risk scale page, and the rating in the risk form.
  """
  use ThreatShieldWeb.ConnCase

  import Phoenix.LiveViewTest
  import ThreatShield.AccountsFixtures
  import ThreatShield.MembersFixtures
  import ThreatShield.OrganisationsFixtures
  import ThreatShield.RisksFixtures
  import ThreatShield.ThreatsFixtures

  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Repo
  alias ThreatShield.Risks.{Risk, RiskScale}

  setup :register_and_log_in_user

  setup %{user: user} do
    organisation = organisation_fixture(user)
    threat = threat_fixture(user, organisation)

    %{
      organisation: organisation,
      threat: threat,
      org_path: ~p"/organisations/#{organisation.id}"
    }
  end

  test "shows the risks in the matrix of the current and the target rating",
       %{conn: conn, user: user, threat: threat, org_path: org_path} do
    high =
      risk_fixture(user, threat.id, %{
        name: "Outage",
        likelihood: 4,
        impact: 5,
        target_likelihood: 2,
        target_impact: 1,
        cost_per_event: 1000,
        events_per_year: 0.5,
        next_review: ~D[2020-01-01]
      })

    risk_fixture(user, threat.id, %{name: "Unrated"})

    {:ok, view, html} = live(conn, "#{org_path}/risk-board")

    current = view |> element("#risk_matrix_current") |> render()
    assert current =~ "Outage"
    assert current =~ "Not rated: 1"
    assert current =~ "Almost certain"

    target = view |> element("#risk_matrix_target") |> render()
    assert target =~ "Outage"
    assert target =~ "Not rated: 1"

    assert html =~ ~s(href="#{org_path}/threats/#{threat.id}/risks/#{high.id}")
    assert html =~ "Top 10 risks by score"
    assert html =~ "500 EUR"
  end

  test "an owner changes the risk scale, others only see it",
       %{conn: conn, user: user, organisation: organisation, threat: threat, org_path: org_path} do
    risk_fixture(user, threat.id, %{likelihood: 3, impact: 3})

    {:ok, view, _html} = live(conn, "#{org_path}/risk-scale")

    view
    |> form("#risk-scale-form",
      organisation: %{
        risk_scale: %{
          medium_from: 10,
          high_from: 20,
          likelihood: %{"4" => %{name: "Daily", description: "Every day"}}
        }
      }
    )
    |> render_submit()

    scale = RiskScale.of(Repo.get!(Organisation, organisation.id))
    assert %RiskScale{medium_from: 10, high_from: 20} = scale
    assert RiskScale.level(scale, :likelihood, 5).name == "Daily"
    assert RiskScale.level(scale, :likelihood, 1).name == "Rare"

    html =
      view
      |> form("#risk-scale-form", organisation: %{risk_scale: %{high_from: 9}})
      |> render_change()

    assert html =~ "must be greater than the limit for medium"

    # The risk with score 9 is now low.
    [risk] = Repo.all(Risk)
    assert Risk.level(risk, scale) == :low

    for role <- [:editor, :viewer] do
      member = confirmed_user_fixture()
      membership_fixture(organisation, member, role)

      {:ok, view, html} = live(log_in_user(build_conn(), member), "#{org_path}/risk-scale")
      refute has_element?(view, "#risk-scale-form")
      assert html =~ "Daily"
      assert html =~ "medium: 10 – 19"
    end
  end

  test "rates a risk in the form and shows the level",
       %{conn: conn, user: user, threat: threat, org_path: org_path} do
    risk = risk_fixture(user, threat.id, %{name: "Fine"})
    path = "#{org_path}/threats/#{threat.id}/risks/#{risk.id}"

    {:ok, view, _html} = live(conn, path <> "/edit")

    html = view |> form("#risk-form", risk: %{likelihood: "4"}) |> render_change()
    assert html =~ "Once or more a year"

    view
    |> form("#risk-form",
      risk: %{
        likelihood: "4",
        impact: "3",
        target_likelihood: "1",
        target_impact: "3",
        treatment: "avoid",
        status: "in_treatment",
        owner_text: "Legal department"
      }
    )
    |> render_submit()

    assert %Risk{likelihood: 4, impact: 3, treatment: :avoid, status: :in_treatment} =
             Repo.get!(Risk, risk.id)

    {:ok, _view, html} = live(conn, path)
    assert html =~ "high"
    assert html =~ "likelihood 4 Likely, impact 3 Moderate"
    assert html =~ "Legal department"
    assert html =~ "avoid"

    {:ok, _view, html} = live(conn, "#{org_path}/threats/#{threat.id}")
    assert html =~ "Legal department"
    assert html =~ "high (12)"
  end
end
