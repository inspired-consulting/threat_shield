defmodule ThreatShield.LinksTest do
  use ThreatShield.DataCase

  import ThreatShield.AccountsFixtures
  import ThreatShield.MembersFixtures
  import ThreatShield.OrganisationsFixtures

  alias ThreatShield.{Assets, Components, Threats}
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Threats.Threat

  setup do
    user = user_fixture()
    organisation = organisation_fixture(user)

    component = fn name, parent ->
      attrs = %{name: name, description: "D", parent_id: parent && parent.id}
      {:ok, component} = Components.create_component(user, organisation, attrs)
      component
    end

    shop = component.("Shop", nil)
    payment = component.("Payment", shop)
    server = component.("Server", nil)

    %{user: user, organisation: organisation, shop: shop, payment: payment, server: server}
  end

  defp threat(context, name, attrs) do
    {:ok, threat} =
      Threats.create_threat(
        context.user,
        context.organisation,
        Map.merge(%{name: name, description: "D"}, attrs)
      )

    threat
  end

  defp asset(context, name, components) do
    attrs = %{name: name, description: "D", component_ids: Enum.map(components, & &1.id)}
    {:ok, asset} = Assets.create_asset(context.user, context.organisation, attrs)
    asset
  end

  defp origins(entities, name) do
    entity = Enum.find(entities, &(&1.name == name))
    for {kind, linked} <- entity.origins, do: {kind, linked.name}
  end

  test "a threat and an asset can have several links", context do
    %{shop: shop, server: server} = context
    data = asset(context, "Data", [shop, server])

    threat =
      threat(context, "Ransomware", %{component_ids: [shop.id, server.id], asset_ids: [data.id]})

    assert threat.components |> Enum.map(& &1.name) |> Enum.sort() == ["Server", "Shop"]
    assert Enum.map(threat.assets, & &1.name) == ["Data"]
    assert data.components |> Enum.map(& &1.name) |> Enum.sort() == ["Server", "Shop"]

    # an update replaces the links, a missing list keeps them
    assert {:ok, threat} =
             Threats.update_threat(context.user, threat, %{component_ids: [server.id]})

    assert Enum.map(threat.components, & &1.name) == ["Server"]
    assert {:ok, threat} = Threats.update_threat(context.user, threat, %{name: "New"})
    assert Enum.map(threat.components, & &1.name) == ["Server"]
    assert Enum.map(threat.assets, & &1.name) == ["Data"]
  end

  test "the page of a component shows the threats of its parts and its assets", context do
    %{user: user, shop: shop, payment: payment, server: server} = context
    card_data = asset(context, "Card data", [payment])
    server_data = asset(context, "Server data", [server])

    threat(context, "Direct", %{component_ids: [shop.id, payment.id]})
    threat(context, "In a part", %{component_ids: [payment.id]})
    threat(context, "Of an asset", %{asset_ids: [card_data.id]})
    threat(context, "Elsewhere", %{component_ids: [server.id], asset_ids: [server_data.id]})
    threat(context, "Not linked", %{})

    threats = Threats.list_for_component(user, shop)

    assert threats |> Enum.map(& &1.name) |> Enum.sort() == ["Direct", "In a part", "Of an asset"]
    assert origins(threats, "Direct") == [component: "Shop", component: "Payment"]
    assert origins(threats, "In a part") == [component: "Payment"]
    assert origins(threats, "Of an asset") == [asset: "Card data"]

    # a part shows only its own
    assert Threats.list_for_component(user, payment) |> Enum.map(& &1.name) |> Enum.sort() ==
             ["Direct", "In a part", "Of an asset"]

    assert Threats.list_for_component(user, server) |> Enum.map(& &1.name) == ["Elsewhere"]

    assets = Assets.list_for_component(user, shop)
    assert Enum.map(assets, & &1.name) == ["Card data"]
    assert origins(assets, "Card data") == [component: "Payment"]

    # The organisation lists all threats, also those without a link.
    assert length(Threats.list_threats(user, context.organisation)) == 5
  end

  test "deleting removes only the links", context do
    %{user: user, shop: shop, payment: payment} = context
    data = asset(context, "Data", [payment])
    threat = threat(context, "T", %{component_ids: [payment.id], asset_ids: [data.id]})

    Components.delete_component_by_id!(user, shop.id)

    assert %Asset{components: []} = Asset |> Repo.get!(data.id) |> Repo.preload(:components)

    assert %Threat{components: [], assets: [_]} =
             Threat |> Repo.get!(threat.id) |> Repo.preload([:components, :assets])

    Assets.delete_asset_by_id(user, data.id)
    assert %Threat{assets: []} = Threat |> Repo.get!(threat.id) |> Repo.preload(:assets)
  end

  test "a viewer cannot change links", context do
    viewer = user_fixture()
    membership_fixture(context.organisation, viewer, :viewer)
    threat = threat(context, "T", %{})

    assert_raise Ecto.NoResultsError, fn ->
      Threats.update_threat(viewer, threat, %{component_ids: [context.shop.id]})
    end

    assert Threats.list_for_component(viewer, context.shop) == []
  end

  test "a user of another organisation sees nothing", context do
    threat(context, "T", %{component_ids: [context.shop.id]})
    assert Threats.list_for_component(user_fixture(), context.shop) == []
    assert Assets.list_for_component(user_fixture(), context.shop) == []
  end
end
