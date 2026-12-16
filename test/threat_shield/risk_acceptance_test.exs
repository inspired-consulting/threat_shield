defmodule ThreatShield.RiskAcceptanceTest do
  @moduledoc """
  Tests the formal acceptance of risks: who may accept, the limit of the risk scale, and when an
  acceptance ends.
  """
  use ThreatShield.DataCase

  import ThreatShield.AccountsFixtures
  import ThreatShield.MembersFixtures
  import ThreatShield.OrganisationsFixtures
  import ThreatShield.RisksFixtures
  import ThreatShield.ThreatsFixtures

  alias ThreatShield.Accounts.Membership
  alias ThreatShield.Organisations
  alias ThreatShield.Risks
  alias ThreatShield.Risks.{Risk, RiskScale}

  @until Date.add(Date.utc_today(), 90)
  @acceptance %{acceptance_reason: "Cheaper than any measure", accepted_until: @until}

  setup do
    user = user_fixture(%{first_name: "Olga", last_name: "Owner"})
    organisation = organisation_fixture(user)
    threat = threat_fixture(user, organisation)
    # score 6: medium on the default scale
    risk = risk_fixture(user, threat.id, %{likelihood: 2, impact: 3, status: :assessed})
    %{user: user, organisation: organisation, threat: threat, risk: risk}
  end

  defp reload(risk), do: Repo.get!(Risk, risk.id)

  test "the owner accepts a risk with a reason and an end date", %{user: user, risk: risk} do
    assert {:ok, accepted} = Risks.accept_risk(user, risk, @acceptance)

    assert %Risk{status: :closed, treatment: :accept, accepted_by: "Olga Owner"} = accepted
    assert accepted.acceptance_reason == "Cheaper than any measure"
    assert accepted.accepted_until == @until
    assert accepted.accepted_by_member_id
    assert Risk.acceptance(accepted, Date.utc_today()) == :active
  end

  test "reason and end date are required, and the end date is in the future",
       %{user: user, risk: risk} do
    assert {:error, changeset} = Risks.accept_risk(user, risk, %{})
    assert %{acceptance_reason: [_], accepted_until: [_]} = errors_on(changeset)

    attrs = %{@acceptance | accepted_until: Date.utc_today()}
    assert {:error, changeset} = Risks.accept_risk(user, risk, attrs)
    assert errors_on(changeset).accepted_until == ["must be in the future"]
    assert reload(risk).accepted_at == nil
  end

  test "only rated risks up to the limit of the scale can be accepted",
       %{user: user, organisation: organisation, threat: threat} do
    unrated = risk_fixture(user, threat.id)
    assert {:error, changeset} = Risks.accept_risk(user, unrated, @acceptance)
    assert errors_on(changeset).likelihood == ["rate the risk before it is accepted"]

    # score 12: high
    high = risk_fixture(user, threat.id, %{likelihood: 3, impact: 4})
    assert {:error, changeset} = Risks.accept_risk(user, high, @acceptance)
    assert errors_on(changeset).likelihood == ["the risk level is too high to be accepted"]

    scale = RiskScale.default() |> Map.put(:accept_up_to, :high) |> RiskScale.to_map()
    scale = Map.update!(scale, :likelihood, &as_params/1) |> Map.update!(:impact, &as_params/1)
    {:ok, _} = Organisations.update_risk_scale(user, organisation.id, %{risk_scale: scale})
    assert {:ok, %Risk{status: :closed}} = Risks.accept_risk(user, high, @acceptance)
  end

  defp as_params(levels), do: levels |> Enum.with_index() |> Map.new(fn {l, i} -> {i, l} end)

  test "editors, viewers, strangers, and members of other organisations cannot accept",
       %{user: user, organisation: organisation, risk: risk} do
    editor = confirmed_user_fixture()
    membership_fixture(organisation, editor, :editor)
    viewer = confirmed_user_fixture()
    membership_fixture(organisation, viewer, :viewer)
    stranger = user_fixture()
    owner_elsewhere = user_fixture()
    organisation_fixture(owner_elsewhere)

    for actor <- [editor, viewer, stranger, owner_elsewhere] do
      assert_raise Ecto.NoResultsError, fn -> Risks.accept_risk(actor, risk, @acceptance) end
    end

    {:ok, _} = Risks.accept_risk(user, risk, @acceptance)

    for actor <- [editor, viewer, stranger, owner_elsewhere] do
      assert_raise Ecto.NoResultsError, fn -> Risks.withdraw_acceptance(actor, risk) end
    end

    assert reload(risk).status == :closed
  end

  test "a closed risk with the treatment accept needs an acceptance",
       %{user: user, threat: threat, risk: risk} do
    attrs = %{name: "N", description: "D", status: :closed, treatment: :accept}
    assert {:error, changeset} = Risks.create_risk(user, threat.id, attrs)
    assert errors_on(changeset).status == [~s(an accepted risk is closed with "Accept risk")]

    assert {:error, _} = Risks.update_risk(user, risk, %{status: :closed, treatment: :accept})

    # The form and the API cannot set the acceptance.
    {:ok, updated} =
      Risks.update_risk(user, risk, %{accepted_by: "Somebody", accepted_until: @until})

    assert updated.accepted_by == nil
    assert reload(risk).accepted_until == nil
  end

  test "a change of the rating, the treatment, or the status ends the acceptance",
       %{user: user, risk: risk} do
    for change <- [%{likelihood: 1}, %{impact: 2}, %{treatment: :reduce}] do
      {:ok, accepted} = Risks.accept_risk(user, risk, @acceptance)
      {:ok, changed} = Risks.update_risk(user, accepted, change)

      assert %Risk{status: :assessed, accepted_at: nil, accepted_by: nil} = changed
      assert reload(risk).accepted_until == nil
    end

    {:ok, accepted} = Risks.accept_risk(user, risk, @acceptance)
    {:ok, changed} = Risks.update_risk(user, accepted, %{status: :in_treatment})
    assert %Risk{status: :in_treatment, accepted_at: nil} = changed

    # Other fields keep it.
    {:ok, accepted} = Risks.accept_risk(user, reload(risk), @acceptance)

    {:ok, changed} =
      Risks.update_risk(user, accepted, %{name: "New name", status: :closed, impact: 2})

    assert %Risk{status: :closed, accepted_by: "Olga Owner"} = changed
  end

  test "an update with an old copy of the risk keeps the acceptance", %{user: user, risk: risk} do
    {:ok, _} = Risks.accept_risk(user, risk, @acceptance)
    # `risk` was loaded before the acceptance.
    {:ok, updated} = Risks.update_risk(user, risk, %{name: "New name"})

    assert %Risk{status: :closed, accepted_by: "Olga Owner"} = updated
  end

  test "the owner withdraws an acceptance", %{user: user, risk: risk} do
    {:ok, accepted} = Risks.accept_risk(user, risk, @acceptance)

    assert {:ok, %Risk{status: :assessed, accepted_at: nil}} =
             Risks.withdraw_acceptance(user, accepted)
  end

  test "an expired acceptance reopens the risk and stays visible", %{user: user, risk: risk} do
    {:ok, _} = Risks.accept_risk(user, risk, @acceptance)
    other = risk_fixture(user, risk.threat_id, %{likelihood: 1, impact: 1})

    {:ok, _} =
      Risks.accept_risk(user, other, %{@acceptance | accepted_until: Date.add(@until, 1)})

    assert Risk.acceptance(reload(risk), Date.add(@until, 1)) == :expired
    assert {1, _} = Risks.reopen_expired_acceptances(Date.add(@until, 1))

    expired = reload(risk)
    assert %Risk{status: :assessed, accepted_by: "Olga Owner"} = expired
    assert Risk.acceptance(expired, Date.add(@until, 1)) == :expired
    assert reload(other).status == :closed

    # Running it again changes nothing.
    assert {0, _} = Risks.reopen_expired_acceptances(Date.add(@until, 1))
  end

  test "the name stays when the member who accepted leaves the organisation",
       %{user: user, organisation: organisation, risk: risk} do
    {:ok, accepted} = Risks.accept_risk(user, risk, @acceptance)
    Repo.delete!(Repo.get_by!(Membership, user_id: user.id, organisation_id: organisation.id))

    assert %Risk{accepted_by_member_id: nil, accepted_by: "Olga Owner"} = reload(accepted)
  end
end
