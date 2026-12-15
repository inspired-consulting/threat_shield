defmodule ThreatShield.ComponentTreeTest do
  use ThreatShield.DataCase

  import ThreatShield.AccountsFixtures
  import ThreatShield.AssetsFixtures
  import ThreatShield.MembersFixtures
  import ThreatShield.OrganisationsFixtures

  alias ThreatShield.Assets.Asset
  alias ThreatShield.Components
  alias ThreatShield.Components.Component

  setup do
    user = user_fixture()
    organisation = organisation_fixture(user)
    %{user: user, organisation: organisation}
  end

  defp create(context, name, parent \\ nil, attrs \\ %{}) do
    attrs = Map.merge(%{name: name, description: "Text", parent_id: parent && parent.id}, attrs)
    Components.create_component(context.user, context.organisation, attrs)
  end

  defp create!(context, name, parent \\ nil, attrs \\ %{}) do
    {:ok, component} = create(context, name, parent, attrs)
    component
  end

  defp move(context, component, parent),
    do:
      Components.update_component(context.user, component, %{"parent_id" => parent && parent.id})

  defp errors(result) do
    assert {:error, changeset} = result
    errors_on(changeset)
  end

  test "components form a tree", context do
    shop = create!(context, "Shop")
    payment = create!(context, "Payment", shop, %{kind: :software, stereotype: :service})
    library = create!(context, "Library", payment, %{stereotype: :library})
    server = create!(context, "Server", shop, %{kind: :hardware, stereotype: :server})
    other = create!(context, "Other")

    all = Components.list_components(context.user, context.organisation)

    assert Component.path(library, all) |> Enum.map(& &1.name) == ["Shop", "Payment"]
    assert Component.path_name(library, all) == "Shop / Payment / Library"
    assert Component.path(shop, all) == []

    assert for({c, depth} <- Component.tree(all, nil), do: {c.name, depth}) ==
             [{"Other", 0}, {"Shop", 0}, {"Payment", 1}, {"Library", 2}, {"Server", 1}]

    assert for({c, depth} <- Component.tree(all, shop.id), do: {c.id, depth}) ==
             [{payment.id, 0}, {library.id, 1}, {server.id, 0}]

    assert Component.kind_label(server) == "hardware, server"
    assert Component.describe(library, all) =~ ~s(It is part of "Shop / Payment".)
    assert Component.describe(other, all) =~ "It is a system."
  end

  test "a name is unique below the same parent", context do
    shop = create!(context, "Shop")
    create!(context, "Database", shop)

    assert errors(create(context, "Shop")).name == ["is already used at this place of the tree"]
    assert errors(create(context, "Database", shop)).name != []

    # the same name at another place
    warehouse = create!(context, "Warehouse")
    database = create!(context, "Database", warehouse)
    create!(context, "Database")

    assert errors(move(context, database, shop)).name != []
  end

  test "the parent belongs to the same organisation", context do
    # The user is a member of the other organisation, too.
    other_organisation = organisation_fixture(context.user)

    {:ok, foreign} =
      Components.create_component(context.user, other_organisation, %{name: "F", description: "D"})

    assert errors(create(context, "Part", foreign)).parent_id == ["does not exist"]

    part = create!(context, "Part")
    assert errors(move(context, part, foreign)).parent_id == ["does not exist"]

    assert errors(Components.update_component(context.user, part, %{"parent_id" => "x"})).parent_id ==
             ["is invalid"]
  end

  test "a move takes the parts along and cannot create a loop", context do
    shop = create!(context, "Shop")
    payment = create!(context, "Payment", shop)
    library = create!(context, "Library", payment)
    warehouse = create!(context, "Warehouse")

    for parent <- [shop, payment, library] do
      assert errors(move(context, shop, parent)).parent_id ==
               ["cannot be the component or one of its parts"]
    end

    assert {:ok, %{parent_id: warehouse_id}} = move(context, payment, warehouse)
    assert warehouse_id == warehouse.id
    assert Repo.get!(Component, library.id).parent_id == payment.id

    # a form sends an empty text for "no parent"
    assert {:ok, %{parent_id: nil}} =
             Components.update_component(context.user, payment, %{"parent_id" => ""})

    # other changes do not move it
    assert {:ok, %{parent_id: shop_id}} = move(context, payment, shop)

    assert {:ok, %{parent_id: ^shop_id}} =
             Components.update_component(context.user, payment, %{name: "New"})
  end

  test "the stereotype fits the kind, and only software has attributes", context do
    assert errors(create(context, "A", nil, %{kind: :hardware, stereotype: :service})).stereotype ==
             ["does not fit the kind hardware"]

    assert errors(create(context, "A", nil, %{kind: :appliance, stereotype: :server})).stereotype !=
             []

    assert errors(create(context, "A", nil, %{kind: :hardware, attributes: %{"Database" => "X"}})).attributes ==
             ["are only for software"]

    assert errors(create(context, "A", nil, %{kind: "car"})).kind == ["is invalid"]

    shop =
      create!(context, "Shop", nil, %{stereotype: :service, attributes: %{"Database" => "X"}})

    assert shop.kind == :software

    # The old stereotype does not fit the new kind.
    assert errors(Components.update_component(context.user, shop, %{kind: :hardware})).stereotype !=
             []

    assert {:ok, %{attributes: attributes, stereotype: :server}} =
             Components.update_component(context.user, shop, %{
               kind: :hardware,
               stereotype: :server
             })

    assert attributes == %{}
  end

  test "deleting a component deletes its parts, but not their assets", context do
    shop = create!(context, "Shop")
    payment = create!(context, "Payment", shop)
    library = create!(context, "Library", payment)
    asset = asset_fixture(context.user, context.organisation, %{component_ids: [library.id]})
    other = create!(context, "Other")

    assert {1, _} = Components.delete_component_by_id!(context.user, payment.id)

    refute Repo.get(Component, library.id)
    assert %Asset{components: []} = Asset |> Repo.get(asset.id) |> Repo.preload(:components)
    assert Repo.get(Component, shop.id)
    assert Repo.get(Component, other.id)
  end

  test "a viewer cannot create or move parts", context do
    shop = create!(context, "Shop")
    part = create!(context, "Part")
    viewer = user_fixture()
    membership_fixture(context.organisation, viewer, :viewer)
    viewer_context = %{context | user: viewer}

    assert_raise Ecto.NoResultsError, fn -> create(viewer_context, "New", shop) end
    assert_raise Ecto.NoResultsError, fn -> move(viewer_context, part, shop) end
    assert Repo.get!(Component, part.id).parent_id == nil
  end

  test "a loop in the data does not stop the functions", context do
    a = create!(context, "A")
    b = create!(context, "B", a)
    Repo.update_all(from(c in Component, where: c.id == ^a.id), set: [parent_id: b.id])

    all = Repo.all(Component)
    assert length(Component.path(Repo.get!(Component, a.id), all)) <= 2
    assert Component.tree(all, nil) == []
    assert length(Component.tree(all, a.id)) <= 2

    # A move below one of them is refused, because the path has no end.
    c = create!(context, "C")
    assert errors(move(context, c, a)).parent_id != []
  end
end
