defmodule ThreatShieldWeb.EntityFormLiveTest do
  @moduledoc """
  Tests creating and editing entities through the form components.
  """
  use ThreatShieldWeb.ConnCase

  import Phoenix.LiveViewTest

  alias ThreatShield.OrganisationsFixtures
  alias ThreatShield.RisksFixtures
  alias ThreatShield.ThreatsFixtures

  alias ThreatShield.Repo
  alias ThreatShield.Components
  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Mitigations.Mitigation
  alias ThreatShield.Risks.Risk
  alias ThreatShield.Components.Component
  alias ThreatShield.Threats.Threat

  setup :register_and_log_in_user

  setup %{user: user} do
    organisation = OrganisationsFixtures.organisation_fixture(user)

    {:ok, component} =
      Components.create_component(user, organisation, %{
        name: "Web shop",
        description: "Sells products",
        attributes: %{}
      })

    threat = ThreatsFixtures.threat_fixture(user, organisation, %{name: "Data theft"})
    risk = RisksFixtures.risk_fixture(user, threat.id, %{name: "Fine"})

    %{
      organisation: organisation,
      component: component,
      threat: threat,
      risk: risk,
      org_path: ~p"/organisations/#{organisation.id}"
    }
  end

  defp switch_tab(view, tab), do: render_hook(view, "switch_tab", %{"tab" => tab})

  test "creates an organisation", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/organisations/new")

    view |> form("#organisation-form", organisation: %{name: "New org"}) |> render_submit()

    assert_patch(view, ~p"/organisations")
    assert render(view) =~ "New org"
    assert Repo.get_by!(Organisation, name: "New org")
  end

  test "creates a component from the components list",
       %{conn: conn, organisation: organisation, org_path: org_path} do
    {:ok, view, _html} = live(conn, org_path)

    view |> element(~s([phx-click="open-create-component-modal"])) |> render_click()

    view
    |> form("#component-form", component: %{name: "Back office", description: "Internal"})
    |> render_submit()

    assert_patch(view, org_path)

    html = render(view)
    assert html =~ "Back office"
    assert html =~ "Web shop"

    assert %Component{description: "Internal"} =
             component = Repo.get_by!(Component, name: "Back office")

    assert component.organisation_id == organisation.id
  end

  test "suggests a key for a new entity, and locks it afterwards",
       %{conn: conn, threat: threat, risk: risk, org_path: org_path} do
    threat_path = "#{org_path}/threats/#{threat.id}"
    {:ok, view, _html} = live(conn, "#{threat_path}/risks/new")
    assert has_element?(view, ~s(#risk-form input[name="risk[key]"][value="R-01"]))

    view |> form("#risk-form", risk: %{name: "Claims", description: "Text"}) |> render_submit()

    assert_patch(view, threat_path)
    assert render(view) =~ "R-01"
    assert %Risk{key: "R-01"} = claims = Repo.get_by!(Risk, name: "Claims")

    {:ok, view, html} = live(conn, "#{threat_path}/risks/#{claims.id}/edit")
    assert html =~ "R-01"
    assert has_element?(view, ~s(#risk-form input[name="risk[key]"][disabled]))
    view |> form("#risk-form", risk: %{name: "Lawsuits"}) |> render_submit()
    assert %Risk{key: "R-01", name: "Lawsuits"} = Repo.reload!(claims)

    # an existing entity without a key shows the suggestion only as an example
    {:ok, view, _html} = live(conn, "#{threat_path}/risks/#{risk.id}/edit")
    assert has_element?(view, ~s(#risk-form input[name="risk[key]"][placeholder="R-02"]))
    refute has_element?(view, ~s(#risk-form input[name="risk[key]"][value]))

    html = view |> form("#risk-form", risk: %{key: "R-01"}) |> render_submit()
    assert html =~ "is already used"
  end

  test "creates an asset from the assets list",
       %{conn: conn, organisation: organisation, org_path: org_path} do
    {:ok, view, _html} = live(conn, org_path)
    switch_tab(view, "assets")

    view |> element(~s([phx-click="open-create-dialog"])) |> render_click()

    view
    |> form("#asset-form", asset: %{name: "Customer data", description: "Personal data"})
    |> render_submit()

    assert_patch(view, org_path)
    assert render(view) =~ "Customer data"

    assert %Asset{} = asset = Repo.get_by!(Asset, name: "Customer data")
    assert asset.organisation_id == organisation.id
  end

  test "creates a threat from the threats list",
       %{conn: conn, organisation: organisation, org_path: org_path} do
    {:ok, view, _html} = live(conn, org_path)
    switch_tab(view, "threats")

    view |> element(~s([phx-click="open-create-dialog"])) |> render_click()

    view
    |> form("#threat-form", threat: %{name: "Ransomware", description: "Encrypts data"})
    |> render_submit()

    assert_patch(view, org_path)
    assert render(view) =~ "Ransomware"

    assert %Threat{} = threat = Repo.get_by!(Threat, name: "Ransomware")
    assert threat.organisation_id == organisation.id
  end

  test "edits a threat", %{conn: conn, threat: threat, org_path: org_path} do
    {:ok, view, _html} = live(conn, org_path <> "/threats/#{threat.id}/edit")

    view |> form("#threat-form", threat: %{name: "Data leak"}) |> render_submit()

    assert_patch(view, org_path <> "/threats/#{threat.id}")
    assert render(view) =~ "Data leak"
    assert Repo.get!(Threat, threat.id).name == "Data leak"
  end

  test "creates a risk for a threat", %{conn: conn, threat: threat, org_path: org_path} do
    {:ok, view, _html} = live(conn, org_path <> "/threats/#{threat.id}/risks/new")

    view
    |> form("#risk-form", risk: %{name: "Loss of customers", description: "Customers leave"})
    |> render_submit()

    assert_patch(view, org_path <> "/threats/#{threat.id}")
    assert render(view) =~ "Loss of customers"

    assert %Risk{} = risk = Repo.get_by!(Risk, name: "Loss of customers")
    assert risk.threat_id == threat.id
  end

  test "shows validation errors for a duplicate component name and a long threat name",
       %{conn: conn, org_path: org_path} do
    {:ok, view, _html} = live(conn, org_path)
    view |> element(~s([phx-click="open-create-component-modal"])) |> render_click()

    html =
      view
      |> form("#component-form", component: %{name: "Web shop", description: "Another one"})
      |> render_submit()

    assert html =~ "is already used by another system of this organisation"
    assert Repo.aggregate(Component, :count) == 1

    {:ok, view, _html} = live(conn, org_path)
    switch_tab(view, "threats")
    view |> element(~s([phx-click="open-create-dialog"])) |> render_click()

    html =
      view
      |> form("#threat-form", threat: %{name: String.duplicate("x", 61), description: "d"})
      |> render_submit()

    assert html =~ "should be at most 60 character(s)"
    refute Repo.get_by(Threat, description: "d")
  end

  test "shows errors only for fields that the user has changed or submitted",
       %{conn: conn, org_path: org_path} do
    {:ok, view, _html} = live(conn, org_path)
    view |> element(~s([phx-click="open-create-component-modal"])) |> render_click()

    # The browser marks fields that the user has not changed yet with "_unused_".
    html =
      view
      |> element("#component-form")
      |> render_change(%{
        "component" => %{"name" => "", "description" => "", "_unused_description" => ""}
      })

    assert count_blank_errors(html) == 1

    html =
      view
      |> form("#component-form", component: %{name: "", description: ""})
      |> render_submit()

    assert count_blank_errors(html) == 2
  end

  defp count_blank_errors(html), do: length(String.split(html, "can&#39;t be blank")) - 1

  test "creates a mitigation for a risk and shows validation errors",
       %{conn: conn, threat: threat, risk: risk, org_path: org_path} do
    risk_path = org_path <> "/threats/#{threat.id}/risks/#{risk.id}"
    {:ok, view, _html} = live(conn, risk_path <> "/mitigations/new")

    html =
      view
      |> form("#mitigation-form",
        mitigation: %{name: String.duplicate("x", 61), description: "Encrypt"}
      )
      |> render_submit()

    assert html =~ "should be at most 60 character(s)"
    refute Repo.get_by(Mitigation, description: "Encrypt")

    view
    |> form("#mitigation-form", mitigation: %{name: "Encryption", description: "Encrypt"})
    |> render_submit()

    assert_patch(view, risk_path)
    assert render(view) =~ "Encryption"

    assert %Mitigation{} = mitigation = Repo.get_by!(Mitigation, name: "Encryption")
    assert mitigation.risk_id == risk.id
  end
end
