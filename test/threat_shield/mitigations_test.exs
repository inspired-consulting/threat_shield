defmodule ThreatShield.MitigationsTest do
  @moduledoc """
  Tests mitigations: links to several risks, due date, owner, and access.
  """
  use ThreatShield.DataCase

  import ThreatShield.AccountsFixtures
  import ThreatShield.MembersFixtures
  import ThreatShield.MitigationsFixtures
  import ThreatShield.OrganisationsFixtures
  import ThreatShield.RisksFixtures
  import ThreatShield.ThreatsFixtures

  alias ThreatShield.Accounts.Membership
  alias ThreatShield.Mitigations
  alias ThreatShield.Mitigations.Mitigation
  alias ThreatShield.Owner
  alias ThreatShield.Risks
  alias ThreatShield.Threats

  setup do
    user = user_fixture()
    organisation = organisation_fixture(user)
    threat = threat_fixture(user, organisation)

    %{
      user: user,
      organisation: organisation,
      threat: threat,
      risk: risk_fixture(user, threat.id, %{name: "Leak"}),
      other_risk: risk_fixture(user, threat.id, %{name: "Fine"})
    }
  end

  defp risk_ids(mitigation),
    do: mitigation |> Repo.preload(:risks, force: true) |> Map.get(:risks) |> Enum.map(& &1.id)

  test "a mitigation reduces several risks",
       %{user: user, organisation: organisation, risk: risk, other_risk: other_risk} do
    {:ok, mitigation} =
      Mitigations.create_mitigation(user, organisation, %{
        name: "Encryption",
        description: "Encrypt the disks",
        risk_ids: [risk.id, other_risk.id],
        due_date: "2027-01-31"
      })

    assert Enum.sort(risk_ids(mitigation)) == Enum.sort([risk.id, other_risk.id])
    assert mitigation.due_date == ~D[2027-01-31]

    assert [%Mitigation{id: id}] = Mitigations.list_for_risk(user, risk)
    assert id == mitigation.id
    assert [%Mitigation{}] = Mitigations.list_for_risk(user, other_risk)

    {:ok, mitigation} = Mitigations.update_mitigation(user, mitigation, %{risk_ids: [risk.id]})
    assert risk_ids(mitigation) == [risk.id]
    assert Mitigations.list_for_risk(user, other_risk) == []

    # A missing list keeps the links.
    {:ok, mitigation} =
      Mitigations.update_mitigation(user, mitigation, %{name: "Disk encryption"})

    assert risk_ids(mitigation) == [risk.id]
  end

  test "a mitigation without a risk is allowed and stays when its risk is deleted",
       %{user: user, organisation: organisation, threat: threat, risk: risk} do
    {:ok, unlinked} =
      Mitigations.create_mitigation(user, organisation, %{name: "Policy", description: "D"})

    assert risk_ids(unlinked) == []

    mitigation = mitigation_fixture(user, risk)
    {1, _} = Risks.delete_risk_by_id!(user, risk.id)
    assert risk_ids(Repo.get!(Mitigation, mitigation.id)) == []

    {:ok, 1} = Threats.delete_threat_by_id(user, threat.id)
    assert Repo.get!(Mitigation, mitigation.id)
    assert length(Mitigations.get_all_mitigations(user, organisation.id)) == 2
  end

  test "the risks must belong to the organisation, also for a member of both",
       %{user: user, organisation: organisation, risk: risk} do
    other = organisation_fixture(user)
    foreign_risk = risk_fixture(user, threat_fixture(user, other).id)

    for ids <- [
          [foreign_risk.id],
          [risk.id, foreign_risk.id],
          ["x"],
          [99_999_999_999_999_999_999]
        ] do
      attrs = %{name: "N", description: "D", risk_ids: ids}
      assert {:error, changeset} = Mitigations.create_mitigation(user, organisation, attrs)
      assert errors_on(changeset).risk_ids == ["must be ids of this organisation"]
    end

    mitigation = mitigation_fixture(user, risk)

    assert {:error, _} =
             Mitigations.update_mitigation(user, mitigation, %{risk_ids: [foreign_risk.id]})

    assert risk_ids(mitigation) == [risk.id]
  end

  test "the owner is a member of the organisation or a text",
       %{user: user, organisation: organisation, risk: risk} do
    member = Repo.get_by!(Membership, user_id: user.id, organisation_id: organisation.id)
    other = organisation_fixture(user)
    foreign = Repo.get_by!(Membership, user_id: user.id, organisation_id: other.id)
    mitigation = mitigation_fixture(user, risk)

    {:ok, mitigation} =
      Mitigations.update_mitigation(user, mitigation, %{owner_member_id: member.id})

    assert Owner.label(mitigation) == user.email

    assert {:error, changeset} =
             Mitigations.update_mitigation(user, mitigation, %{owner_member_id: foreign.id})

    assert errors_on(changeset).owner_member_id == ["is not a member"]

    {:ok, mitigation} =
      Mitigations.update_mitigation(user, mitigation, %{owner_member_id: nil, owner_text: "IT"})

    assert Owner.label(mitigation) == "IT"
  end

  test "a mitigation is overdue after its due date while it is not done" do
    today = ~D[2026-12-15]

    assert Mitigation.overdue?(%Mitigation{due_date: ~D[2026-12-14], status: :open}, today)
    assert Mitigation.overdue?(%Mitigation{due_date: ~D[2026-12-14], status: :failed}, today)
    refute Mitigation.overdue?(%Mitigation{due_date: ~D[2026-12-15], status: :open}, today)
    refute Mitigation.overdue?(%Mitigation{due_date: ~D[2026-12-14], status: :implemented}, today)
    refute Mitigation.overdue?(%Mitigation{status: :open}, today)

    assert Mitigation.implemented?(%Mitigation{status: :verified})
    refute Mitigation.implemented?(%Mitigation{status: :in_progress})
  end

  test "a viewer and a stranger cannot create or change mitigations",
       %{user: user, organisation: organisation, risk: risk} do
    viewer = confirmed_user_fixture()
    membership_fixture(organisation, viewer, :viewer)
    stranger = user_fixture()
    mitigation = mitigation_fixture(user, risk)

    for actor <- [viewer, stranger] do
      assert_raise Ecto.NoResultsError, fn ->
        Mitigations.create_mitigation(actor, organisation, %{name: "N", description: "D"})
      end

      assert_raise Ecto.NoResultsError, fn ->
        Mitigations.update_mitigation(actor, mitigation, %{risk_ids: []})
      end
    end

    assert Mitigations.get_all_mitigations(stranger, organisation.id) == []
    assert [_] = Mitigations.get_all_mitigations(viewer, organisation.id)
    assert risk_ids(mitigation) == [risk.id]
  end
end
