defmodule ThreatShield.RiskRatingTest do
  @moduledoc """
  Tests the rating of risks, the risk scale of the organisation, and the owner of risks.
  """
  use ThreatShield.DataCase

  import ThreatShield.AccountsFixtures
  import ThreatShield.MembersFixtures
  import ThreatShield.OrganisationsFixtures
  import ThreatShield.RisksFixtures
  import ThreatShield.ThreatsFixtures

  alias ThreatShield.Accounts.{Membership, Organisation}
  alias ThreatShield.Organisations
  alias ThreatShield.Owner
  alias ThreatShield.Risks
  alias ThreatShield.Risks.{Risk, RiskScale}

  setup do
    user = user_fixture()
    organisation = organisation_fixture(user)
    threat = threat_fixture(user, organisation)

    %{user: user, organisation: organisation, threat: threat}
  end

  defp scale_params(limits \\ [medium_from: 4, high_from: 13]) do
    level = fn i -> %{"name" => "Level #{i}", "description" => "Text #{i}"} end
    levels = Map.new(0..4, &{to_string(&1), level.(&1 + 1)})

    %{
      "likelihood" => levels,
      "impact" => levels,
      "medium_from" => limits[:medium_from],
      "high_from" => limits[:high_from]
    }
  end

  test "the score is likelihood × impact, and the limits give the level" do
    scale = RiskScale.default()

    assert RiskScale.score(3, 4) == 12
    assert RiskScale.score(nil, 4) == nil
    assert RiskScale.score(0, 4) == nil

    assert RiskScale.risk_level(scale, 4) == :low
    assert RiskScale.risk_level(scale, 5) == :medium
    assert RiskScale.risk_level(scale, 10) == :high
    assert RiskScale.risk_level(scale, nil) == nil

    risk = %Risk{likelihood: 1, impact: 4, target_likelihood: 5, target_impact: 5}
    assert Risk.level(risk, scale) == :low
    assert Risk.level(risk, scale, :target) == :high
    assert Risk.level(%Risk{}, scale) == nil
  end

  test "an organisation without its own scale uses the default scale",
       %{organisation: organisation} do
    assert RiskScale.of(organisation) == RiskScale.default()
    assert RiskScale.level(RiskScale.default(), :impact, 5).name == "Severe"
    assert RiskScale.level(RiskScale.default(), :impact, 6) == nil
  end

  test "an owner changes the scale of the own organisation only",
       %{user: user, organisation: organisation} do
    other = organisation_fixture(user)

    {:ok, %Organisation{} = updated} =
      Organisations.update_risk_scale(user, organisation.id, %{"risk_scale" => scale_params()})

    scale = RiskScale.of(Repo.get!(Organisation, organisation.id))
    assert scale == updated.risk_scale
    assert %RiskScale{medium_from: 4, high_from: 13} = scale
    assert RiskScale.level(scale, :likelihood, 1).name == "Level 1"
    assert RiskScale.of(Repo.get!(Organisation, other.id)) == RiskScale.default()

    # a second change replaces the levels
    params = put_in(scale_params(), ["impact", "4", "name"], "Disaster")
    {:ok, _} = Organisations.update_risk_scale(user, organisation.id, %{"risk_scale" => params})
    scale = RiskScale.of(Repo.get!(Organisation, organisation.id))
    assert RiskScale.level(scale, :impact, 5).name == "Disaster"
    assert length(scale.impact) == 5
  end

  test "the scale needs five levels and limits in order", %{
    user: user,
    organisation: organisation
  } do
    for {params, field} <- [
          {scale_params(medium_from: 10, high_from: 10), :high_from},
          {scale_params(medium_from: 1, high_from: 10), :medium_from},
          {scale_params(medium_from: 5, high_from: 26), :high_from},
          {Map.update!(scale_params(), "impact", &Map.delete(&1, "4")), :impact},
          {put_in(scale_params(), ["likelihood", "0", "name"], ""), :likelihood}
        ] do
      assert {:error, changeset} =
               Organisations.update_risk_scale(user, organisation.id, %{"risk_scale" => params})

      assert Map.has_key?(errors_on(changeset).risk_scale, field)
    end

    assert RiskScale.of(Repo.get!(Organisation, organisation.id)) == RiskScale.default()
  end

  test "editors and viewers cannot change the scale", %{organisation: organisation} do
    for role <- [:editor, :viewer] do
      member = confirmed_user_fixture()
      membership_fixture(organisation, member, role)

      assert_raise Ecto.NoResultsError, fn ->
        Organisations.update_risk_scale(member, organisation.id, %{"risk_scale" => scale_params()})
      end
    end

    stranger = user_fixture()

    assert_raise Ecto.NoResultsError, fn ->
      Organisations.update_risk_scale(stranger, organisation.id, %{"risk_scale" => scale_params()})
    end
  end

  test "create and update save the rating, the treatment, the owner, and the reviews",
       %{user: user, organisation: organisation, threat: threat} do
    member = Repo.get_by!(Membership, user_id: user.id, organisation_id: organisation.id)

    {:ok, risk} =
      Risks.create_risk(user, threat.id, %{
        name: "Fine",
        description: "D",
        likelihood: 2,
        impact: "5",
        treatment: "share",
        status: "assessed",
        rating_reason: "Insurance",
        owner_member_id: member.id,
        next_review: "2027-05-01"
      })

    assert %Risk{likelihood: 2, impact: 5, treatment: :share, status: :assessed} = risk
    assert risk.next_review == ~D[2027-05-01]
    assert Owner.label(risk) == user.email
    assert Risk.score(risk) == 10

    {:ok, risk} =
      Risks.update_risk(user, risk, %{target_likelihood: 1, target_impact: 5, impact: nil})

    assert %Risk{impact: nil, target_likelihood: 1, target_impact: 5} = risk
    assert Risk.score(risk) == nil
    assert Risk.score(risk, :target) == 5

    assert {:error, changeset} = Risks.update_risk(user, risk, %{owner_text: "Insurer"})
    assert errors_on(changeset).owner_text == ["choose a member or enter a text, not both"]
  end

  test "the owner of a risk is a member of its organisation",
       %{user: user, organisation: organisation, threat: threat} do
    other = organisation_fixture(user)
    foreign = Repo.get_by!(Membership, user_id: user.id, organisation_id: other.id)
    risk = risk_fixture(user, threat.id)

    assert {:error, changeset} = Risks.update_risk(user, risk, %{owner_member_id: foreign.id})
    assert errors_on(changeset).owner_member_id == ["is not a member"]

    colleague = confirmed_user_fixture()
    membership = membership_fixture(organisation, colleague, :editor)
    {:ok, risk} = Risks.update_risk(user, risk, %{owner_member_id: membership.id})
    assert Owner.label(risk) == colleague.email

    {:ok, _} = ThreatShield.Members.delete_membership_by_id(user, organisation.id, membership.id)
    assert Owner.label(Risks.get_risk!(user, risk.id)) == nil
  end

  test "a viewer cannot change a risk", %{user: user, organisation: organisation, threat: threat} do
    viewer = confirmed_user_fixture()
    membership_fixture(organisation, viewer, :viewer)
    risk = risk_fixture(user, threat.id)

    assert_raise Ecto.NoResultsError, fn ->
      Risks.update_risk(viewer, risk, %{likelihood: 5})
    end

    assert Repo.get!(Risk, risk.id).likelihood == nil
  end
end
