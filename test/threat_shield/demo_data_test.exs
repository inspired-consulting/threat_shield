defmodule ThreatShield.DemoDataTest do
  use ThreatShield.DataCase

  import ThreatShield.AccountsFixtures

  alias ThreatShield.Accounts
  alias ThreatShield.Accounts.{Membership, Organisation, User}
  alias ThreatShield.DemoData
  alias ThreatShield.Mitigations.Mitigation
  alias ThreatShield.Organisations
  alias ThreatShield.Risks.Risk

  @password "a demo password"

  defp demo_user(role),
    do: Accounts.get_user_by_email_and_password("#{role}@demo.example.com", @password)

  test "creates an organisation with a confirmed user for each role" do
    assert DemoData.create(@password) == {:ok, :created}

    for role <- [:owner, :editor, :viewer] do
      user = demo_user(role)
      assert user.confirmed_at
      assert user.global_roles == []
      assert [organisation] = Organisations.list_organisations(user)
      assert Repo.get_by!(Membership, user_id: user.id).role == role

      organisation = Organisations.get_organisation!(user, organisation.id)
      assert length(organisation.components) == 7
      assert length(organisation.assets) == 4
      assert length(organisation.threats) == 5
    end

    statuses = Repo.all(from r in Risk, select: r.status, distinct: true)
    assert Enum.sort(statuses) == Enum.sort(Ecto.Enum.values(Risk, :status))
    assert Repo.aggregate(Mitigation, :count) == 4
    assert Repo.aggregate(from(l in "mitigation_risks", select: l.risk_id), :count) == 5
    assert Repo.aggregate(from(r in Risk, where: not is_nil(r.owner_member_id)), :count) == 2
    assert Repo.aggregate(from(r in Risk, where: not is_nil(r.likelihood)), :count) == 4

    keys = Repo.all(from r in Risk, select: r.key, order_by: r.key)
    assert keys == ~w(R-01 R-02 R-03 R-04 R-05)
  end

  test "does nothing if the demo organisation exists" do
    assert DemoData.create(@password) == {:ok, :created}
    assert DemoData.create(@password) == {:ok, :exists}
    assert DemoData.create("another password") == {:ok, :exists}
    assert Repo.aggregate(Organisation, :count) == 1
  end

  test "creates the organisation again after it was deleted" do
    assert DemoData.create(@password) == {:ok, :created}
    [organisation] = Organisations.list_organisations(demo_user(:owner))
    Organisations.delete_org_by_id!(demo_user(:owner), organisation.id)

    assert DemoData.create(@password) == {:ok, :created}
    assert Repo.aggregate(Organisation, :count) == 1
    assert Repo.aggregate(User, :count) == 3
  end

  test "does not use an account that somebody else registered" do
    user = user_fixture(%{email: "editor@demo.example.com"})

    assert {:error, message} = DemoData.create(@password)
    assert message =~ "editor@demo.example.com exists already"
    assert Repo.aggregate(Organisation, :count) == 0
    assert Repo.all(User) |> Enum.map(& &1.id) == [user.id]
    refute Repo.reload!(user).confirmed_at
  end

  test "refuses a short password" do
    assert {:error, message} = DemoData.create("short")
    assert message =~ "should be at least"
    refute message =~ "short"
  end
end
