defmodule ThreatShield.AssetProtectionTest do
  @moduledoc """
  Tests the protection need, the classification, the owner, and the reviews of assets.
  """
  use ThreatShield.DataCase

  import ThreatShield.AccountsFixtures
  import ThreatShield.AssetsFixtures
  import ThreatShield.MembersFixtures
  import ThreatShield.OrganisationsFixtures

  alias ThreatShield.Accounts.Membership
  alias ThreatShield.Assets
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Members
  alias ThreatShield.Owner

  setup do
    user = user_fixture()
    organisation = organisation_fixture(user)
    member = Repo.get_by!(Membership, user_id: user.id, organisation_id: organisation.id)

    %{user: user, organisation: organisation, member: member}
  end

  test "the protection need is the highest of the three values" do
    assert Asset.protection_need(%Asset{}) == nil
    assert Asset.protection_need(%Asset{integrity: 2}) == 2
    assert Asset.protection_need(%Asset{confidentiality: 5, integrity: 2, availability: 3}) == 5
  end

  test "a review is due after the date of the next review" do
    asset = %Asset{next_review: ~D[2026-12-01]}

    refute ThreatShield.Review.due?(asset, ~D[2026-12-01])
    assert ThreatShield.Review.due?(asset, ~D[2026-12-02])
    refute ThreatShield.Review.due?(%Asset{}, ~D[2026-12-02])
  end

  test "create and update save the new fields", %{user: user, organisation: organisation} do
    attrs = %{
      name: "Customer data",
      description: "Names",
      confidentiality: 5,
      availability: "3",
      classification: "strictly_confidential",
      owner_text: "Head of sales",
      last_review: "2026-01-15",
      next_review: ~D[2027-01-15]
    }

    {:ok, asset} = Assets.create_asset(user, organisation, attrs)

    assert %Asset{
             confidentiality: 5,
             integrity: nil,
             availability: 3,
             classification: :strictly_confidential,
             last_review: ~D[2026-01-15],
             next_review: ~D[2027-01-15]
           } = asset

    assert Owner.label(asset) == "Head of sales"

    {:ok, asset} = Assets.update_asset(user, asset, %{integrity: 2, classification: nil})
    assert %Asset{confidentiality: 5, integrity: 2, classification: nil} = asset
  end

  test "the owner is a member of the organisation or a text",
       %{user: user, organisation: organisation, member: member} do
    asset = asset_fixture(user, organisation)

    {:ok, asset} = Assets.update_asset(user, asset, %{"owner_member_id" => "#{member.id}"})
    assert asset.owner_member_id == member.id
    assert Owner.label(asset) == user.email

    assert {:error, changeset} = Assets.update_asset(user, asset, %{owner_text: "Sales"})
    assert errors_on(changeset).owner_text == ["choose a member or enter a text, not both"]

    {:ok, asset} = Assets.update_asset(user, asset, %{owner_member_id: "", owner_text: "Sales"})
    assert asset.owner_member_id == nil
    assert Owner.label(asset) == "Sales"
  end

  test "the owner must be a member of the same organisation",
       %{user: user, organisation: organisation} do
    other_organisation = organisation_fixture(user)

    foreign =
      Repo.get_by!(Membership, user_id: user.id, organisation_id: other_organisation.id)

    asset = asset_fixture(user, organisation)

    for id <- [foreign.id, "x", 99_999_999_999_999_999_999, -1] do
      assert {:error, changeset} = Assets.update_asset(user, asset, %{owner_member_id: id})
      assert errors_on(changeset).owner_member_id == ["is not a member"]

      attrs = %{name: "N", description: "D", owner_member_id: id}
      assert {:error, _changeset} = Assets.create_asset(user, organisation, attrs)
    end
  end

  test "an asset has no owner when the member leaves", %{user: user, organisation: organisation} do
    colleague = confirmed_user_fixture()
    membership = membership_fixture(organisation, colleague, :editor)

    asset = asset_fixture(user, organisation, %{owner_member_id: membership.id})
    assert Owner.label(asset) == colleague.email

    {:ok, _} = Members.delete_membership_by_id(user, organisation.id, membership.id)

    asset = Assets.get_asset!(user, asset.id)
    assert asset.owner_member_id == nil
    assert Owner.label(asset) == nil
  end

  test "a viewer cannot set the owner", %{user: user, organisation: organisation, member: member} do
    viewer = confirmed_user_fixture()
    membership_fixture(organisation, viewer, :viewer)
    asset = asset_fixture(user, organisation)

    assert_raise Ecto.NoResultsError, fn ->
      Assets.update_asset(viewer, asset, %{owner_member_id: member.id})
    end

    assert Repo.get!(Asset, asset.id).owner_member_id == nil
  end

  test "the owner options are the members, only for a member",
       %{user: user, organisation: organisation, member: member} do
    colleague =
      confirmed_user_fixture()
      |> Ecto.Changeset.change(first_name: "Ada", last_name: "Lovelace")
      |> Repo.update!()

    colleague_membership = membership_fixture(organisation, colleague, :viewer)
    organisation_fixture(user_fixture())

    assert Owner.options(user, organisation.id) ==
             Enum.sort_by(
               [{"Ada Lovelace", colleague_membership.id}, {user.email, member.id}],
               fn {name, _} -> String.downcase(name) end
             )

    assert Owner.options(colleague, organisation.id) == Owner.options(user, organisation.id)
    assert Owner.options(user_fixture(), organisation.id) == []
  end
end
