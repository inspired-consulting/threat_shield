defmodule ThreatShieldWeb.ComponentLiveTest do
  use ThreatShieldWeb.ConnCase

  alias ThreatShield.AccountsFixtures
  alias ThreatShield.OrganisationsFixtures
  alias ThreatShield.ComponentsFixtures

  @create_attrs %{attributes: %{}, name: "some name", description: "some description"}

  defp create_component(_) do
    user = AccountsFixtures.user_fixture()
    organisation = OrganisationsFixtures.organisation_fixture(user)
    component = ComponentsFixtures.component_fixture(user, organisation, @create_attrs)
    %{user: user, organisation: organisation, component: component}
  end

  describe "Index" do
    setup [:create_component]
  end
end
