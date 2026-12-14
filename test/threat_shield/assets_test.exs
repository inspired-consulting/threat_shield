defmodule ThreatShield.AssetsTest do
  use ExUnit.Case
  use ThreatShield.DataCase

  alias ThreatShield.OrganisationsFixtures
  alias ThreatShield.AccountsFixtures
  alias ThreatShield.AssetsFixtures
  alias ThreatShield.ThreatsFixtures
  alias ThreatShield.Threats.Threat
  alias ThreatShield.Assets
  alias ThreatShield.Assets.Asset

  describe "assets" do
    test "create_asset/3 with valid data creates an asset" do
      user = AccountsFixtures.user_fixture()
      organisation = OrganisationsFixtures.organisation_fixture(user)

      valid_attrs = %{
        name: "some_name",
        description: "some description",
        organisation: "some organisation"
      }

      assert {:ok, %Asset{}} = Assets.create_asset(user, organisation, valid_attrs)
    end

    test "delete_asset_by_id/2 keeps the threats of the asset and clears the reference" do
      user = AccountsFixtures.user_fixture()
      organisation = OrganisationsFixtures.organisation_fixture(user)
      asset = AssetsFixtures.asset_fixture(user, organisation)
      threat = ThreatsFixtures.threat_fixture(user, organisation, %{asset_id: asset.id})

      assert {1, _} = Assets.delete_asset_by_id(user, asset.id)

      refute Repo.get(Asset, asset.id)
      assert %Threat{asset_id: nil} = Repo.get(Threat, threat.id)
    end

    test "a component of another organisation is rejected, also for a member of both organisations" do
      user = AccountsFixtures.user_fixture()
      organisation = OrganisationsFixtures.organisation_fixture(user)
      other_organisation = OrganisationsFixtures.organisation_fixture(user)

      {:ok, foreign_component} =
        ThreatShield.Components.create_component(user, other_organisation, %{
          name: "some component",
          description: "some description"
        })

      attrs = %{name: "some name", description: "text", component_id: foreign_component.id}

      assert_raise Ecto.NoResultsError, fn ->
        Assets.create_asset(user, organisation, attrs)
      end

      asset = AssetsFixtures.asset_fixture(user, organisation)

      assert_raise Ecto.NoResultsError, fn ->
        Assets.update_asset(user, Assets.get_asset!(user, asset.id), attrs)
      end

      assert Repo.get!(Asset, asset.id).component_id == nil
    end

    test "create and update calculate the overall criticality" do
      user = AccountsFixtures.user_fixture()
      organisation = OrganisationsFixtures.organisation_fixture(user)

      asset =
        AssetsFixtures.asset_fixture(user, organisation, %{
          criticality_loss: 1,
          criticality_theft: 2,
          criticality_publication: 3
        })

      assert asset.criticality_overall == 2.0

      asset = Assets.get_asset!(user, asset.id)
      {:ok, asset} = Assets.update_asset(user, asset, %{criticality_loss: 4})
      assert asset.criticality_overall == 3.0

      asset = Assets.get_asset!(user, asset.id)
      {:ok, asset} = Assets.update_asset(user, asset, %{criticality_overall: 5})
      assert asset.criticality_overall == 5.0
    end
  end
end
