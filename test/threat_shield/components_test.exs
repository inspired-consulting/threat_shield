defmodule ThreatShield.ComponentsTest do
  use ExUnit.Case
  use ThreatShield.DataCase

  alias ThreatShield.Components
  alias ThreatShield.Components.Component
  alias ThreatShield.AccountsFixtures
  alias ThreatShield.AssetsFixtures
  alias ThreatShield.OrganisationsFixtures
  alias ThreatShield.RisksFixtures
  alias ThreatShield.ThreatsFixtures
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Risks.Risk
  alias ThreatShield.Threats.Threat

  describe "components" do
    test "create_component/3 with valid data creates a component" do
      user = AccountsFixtures.user_fixture()
      organisation = OrganisationsFixtures.organisation_fixture(user)
      valid_attrs = %{name: "some name", description: "some description"}

      assert {:ok, %Component{} = component} =
               Components.create_component(user, organisation, valid_attrs)

      assert component.attributes == %{}
      assert Repo.get!(Component, component.id).attributes == %{}
      assert Component.describe(component) =~ "some name"
    end

    test "delete_component_by_id!/2 keeps the assets and threats and removes the links" do
      user = AccountsFixtures.user_fixture()
      organisation = OrganisationsFixtures.organisation_fixture(user)

      {:ok, component} =
        Components.create_component(user, organisation, %{name: "a component", description: "d"})

      asset = AssetsFixtures.asset_fixture(user, organisation, %{component_ids: [component.id]})

      threat =
        ThreatsFixtures.threat_fixture(user, organisation, %{
          component_ids: [component.id],
          asset_ids: [asset.id]
        })

      risk = RisksFixtures.risk_fixture(user, threat.id)
      other_threat = ThreatsFixtures.threat_fixture(user, organisation, %{name: "other"})

      assert {1, _} = Components.delete_component_by_id!(user, component.id)

      refute Repo.get(Component, component.id)
      assert %Asset{components: []} = Asset |> Repo.get(asset.id) |> Repo.preload(:components)

      assert %Threat{components: [], assets: [%Asset{}]} =
               Threat |> Repo.get(threat.id) |> Repo.preload([:components, :assets])

      assert Repo.get(Risk, risk.id)
      assert Repo.get(Threat, other_threat.id)
    end
  end
end
