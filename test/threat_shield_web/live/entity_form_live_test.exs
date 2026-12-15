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
  alias ThreatShield.Accounts.Membership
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

  test "creates a part of a system, shows the path, and moves it",
       %{conn: conn, component: shop, org_path: org_path} do
    shop_path = "#{org_path}/components/#{shop.id}"
    {:ok, view, _html} = live(conn, shop_path)
    switch_tab(view, "components")
    assert render(view) =~ "This component has no parts."
    view |> element(~s([phx-click="open-create-component-modal"])) |> render_click()

    # The attributes are only for software.
    assert has_element?(view, ~s(#component-form input[name="Database"]))
    html = view |> form("#component-form", component: %{kind: "hardware"}) |> render_change()
    refute has_element?(view, ~s(#component-form input[name="Database"]))
    assert html =~ "client device"
    view |> form("#component-form", component: %{kind: "software"}) |> render_change()

    view
    |> form("#component-form",
      component: %{
        name: "Payment",
        description: "Payments",
        kind: "software",
        stereotype: "service"
      }
    )
    |> render_submit()

    assert %Component{kind: :software, stereotype: :service} =
             payment = Repo.get_by!(Component, name: "Payment")

    assert payment.parent_id == shop.id
    assert render(view) =~ "Payment"

    # the breadcrumbs show the system
    {:ok, view, html} = live(conn, "#{org_path}/components/#{payment.id}")
    assert has_element?(view, ~s(nav[aria-label="breadcrumb"] a[href="#{shop_path}"]), "Web shop")
    assert html =~ "software, service"

    # The organisation lists only the systems.
    {:ok, _view, html} = live(conn, org_path)
    assert html =~ "Web shop"
    refute html =~ "Payments"

    # A component cannot be moved below itself.
    {:ok, view, _html} = live(conn, "#{shop_path}/edit")
    refute has_element?(view, ~s(#component-form option[value="#{payment.id}"]))
    refute has_element?(view, ~s(#component-form option[value="#{shop.id}"]))

    {:ok, view, _html} = live(conn, "#{org_path}/components/#{payment.id}/edit")
    assert has_element?(view, ~s(#component-form option[value="#{shop.id}"][selected]))
    view |> form("#component-form", component: %{parent_id: ""}) |> render_submit()
    assert Repo.reload!(payment).parent_id == nil
  end

  test "links a threat with several components, and shows it on the page of the system",
       %{
         conn: conn,
         user: user,
         organisation: organisation,
         component: shop,
         threat: threat,
         org_path: org_path
       } do
    {:ok, payment} =
      Components.create_component(user, organisation, %{
        name: "Payment",
        description: "D",
        parent_id: shop.id
      })

    {:ok, server} =
      Components.create_component(user, organisation, %{name: "Server", description: "D"})

    # not linked yet
    {:ok, view, _html} = live(conn, org_path)
    assert switch_tab(view, "threats") =~ "not linked"

    {:ok, view, _html} = live(conn, "#{org_path}/threats/#{threat.id}/edit")

    view
    |> form("#threat-form", threat: %{component_ids: ["", payment.id, server.id]})
    |> render_submit()

    assert %Threat{components: components} =
             Threat |> Repo.get!(threat.id) |> Repo.preload(:components)

    assert components |> Enum.map(& &1.name) |> Enum.sort() == ["Payment", "Server"]

    {:ok, _view, html} = live(conn, "#{org_path}/threats/#{threat.id}")
    assert html =~ ~s(href="#{org_path}/components/#{payment.id}")

    # The system shows the threat of its part, and names the part.
    {:ok, view, _html} = live(conn, "#{org_path}/components/#{shop.id}")
    html = switch_tab(view, "threats")
    assert html =~ "Data theft"
    assert html =~ "Payment (part)"

    # An empty selection removes the links.
    {:ok, view, _html} = live(conn, "#{org_path}/threats/#{threat.id}/edit")
    view |> form("#threat-form", threat: %{component_ids: [""]}) |> render_submit()
    assert (Threat |> Repo.get!(threat.id) |> Repo.preload(:components)).components == []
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

  test "rates an asset and names its owner",
       %{conn: conn, user: user, organisation: organisation, org_path: org_path} do
    asset = ThreatShield.AssetsFixtures.asset_fixture(user, organisation, %{name: "Orders"})
    member = Repo.get_by!(Membership, user_id: user.id, organisation_id: organisation.id)

    {:ok, view, _html} = live(conn, "#{org_path}/assets/#{asset.id}/show/edit")

    html =
      view
      |> form("#asset-form",
        asset: %{owner_member_id: member.id, owner_text: "Sales", confidentiality: 4}
      )
      |> render_submit()

    assert html =~ "choose a member or enter a text, not both"

    view
    |> form("#asset-form",
      asset: %{
        confidentiality: 4,
        availability: 2,
        classification: "confidential",
        owner_member_id: member.id,
        owner_text: "",
        next_review: "2020-01-01"
      }
    )
    |> render_submit()

    assert %Asset{confidentiality: 4, availability: 2, classification: :confidential} =
             asset = Repo.get!(Asset, asset.id)

    assert asset.owner_member_id == member.id

    {:ok, _view, html} = live(conn, "#{org_path}/assets/#{asset.id}")
    assert html =~ user.email
    assert html =~ "overdue"

    {:ok, view, _html} = live(conn, org_path)
    html = switch_tab(view, "assets")
    assert html =~ "confidential"
    assert html =~ "review overdue"
  end

  test "links a mitigation with several risks, and lists it in the organisation",
       %{conn: conn, user: user, threat: threat, risk: risk, org_path: org_path} do
    other_risk = RisksFixtures.risk_fixture(user, threat.id, %{name: "Outage"})

    # created on the tab of the organisation, without a risk
    {:ok, view, _html} = live(conn, org_path)
    switch_tab(view, "mitigations")
    view |> element(~s(#mitigations [phx-click="open-create-dialog"])) |> render_click()

    view
    |> form("#mitigation-form", mitigation: %{name: "Backup", description: "Daily copy"})
    |> render_submit()

    assert render(view) =~ "Backup"
    assert render(view) =~ "not linked"
    mitigation = Repo.get_by!(Mitigation, name: "Backup")

    {:ok, view, _html} = live(conn, "#{org_path}/mitigations/#{mitigation.id}/edit")

    view
    |> form("#mitigation-form",
      mitigation: %{risk_ids: ["", risk.id, other_risk.id], due_date: "2020-01-31"}
    )
    |> render_submit()

    {:ok, _view, html} = live(conn, "#{org_path}/mitigations/#{mitigation.id}")
    assert html =~ ~s(href="#{org_path}/threats/#{threat.id}/risks/#{risk.id}")
    assert html =~ ~s(href="#{org_path}/threats/#{threat.id}/risks/#{other_risk.id}")
    assert html =~ "overdue"

    # Both risks list it.
    for r <- [risk, other_risk] do
      {:ok, _view, html} = live(conn, "#{org_path}/threats/#{threat.id}/risks/#{r.id}")
      assert html =~ "Backup"
    end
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

    assert html =~ "is already used at this place of the tree"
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
    {:ok, view, _html} = live(conn, risk_path)
    view |> element(~s(#mitigations [phx-click="open-create-dialog"])) |> render_click()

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
    assert [%{id: risk_id}] = Repo.preload(mitigation, :risks).risks
    assert risk_id == risk.id
  end
end
