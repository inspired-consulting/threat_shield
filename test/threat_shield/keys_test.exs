defmodule ThreatShield.KeysTest do
  use ThreatShield.DataCase

  import ThreatShield.AccountsFixtures
  import ThreatShield.MembersFixtures
  import ThreatShield.OrganisationsFixtures

  alias ThreatShield.{Assets, Components, Keys, Mitigations, Risks, Threats}
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Components.Component
  alias ThreatShield.Mitigations.Mitigation
  alias ThreatShield.Risks.Risk
  alias ThreatShield.Threats.Threat

  setup do
    user = user_fixture()
    %{user: user, organisation: organisation_fixture(user)}
  end

  defp attrs(key),
    do: %{name: "Name #{System.unique_integer([:positive])}", description: "Text", key: key}

  # Creates one entity of each kind, with the same options.
  defp create_all(user, organisation, key, opts) do
    attrs = attrs(key)
    {:ok, component} = Components.create_component(user, organisation, attrs, opts)
    {:ok, asset} = Assets.create_asset(user, organisation, attrs, opts)
    {:ok, threat} = Threats.create_threat(user, organisation, attrs, opts)
    {:ok, risk} = Risks.create_risk(user, threat.id, attrs, opts)
    {:ok, mitigation} = Mitigations.create_mitigation(user, organisation, attrs, opts)
    [component, Repo.preload(asset, :organisation), threat, risk, mitigation]
  end

  defp update_entity(user, entity, attrs) do
    case entity do
      %Component{} -> Components.update_component(user, entity, attrs)
      %Asset{} -> Assets.update_asset(user, entity, attrs)
      %Threat{} -> Threats.update_threat(user, entity, attrs)
      %Risk{} -> Risks.update_risk(user, entity, attrs)
      %Mitigation{} -> Mitigations.update_mitigation(user, entity, attrs)
    end
  end

  defp create_asset(context, key),
    do: Assets.create_asset(context.user, context.organisation, attrs(key))

  test "each kind of entity has its own numbers", %{user: user, organisation: organisation} do
    entities = create_all(user, organisation, nil, auto_key: true)
    assert Enum.map(entities, & &1.key) == ~w(C-01 A-01 T-01 R-01 M-01)
    assert Enum.all?(entities, &(&1.organisation_id == organisation.id))

    for %schema{key: key} <- entities do
      next = String.replace(key, "01", "02")
      assert Keys.suggest(user, organisation.id, schema) == next
      # a suggestion does not reserve the key
      assert Keys.suggest(user, organisation.id, schema) == next
    end
  end

  test "a key is optional, and cannot be changed once it is set", context do
    %{user: user, organisation: organisation} = context

    for entity <- create_all(user, organisation, nil, []) do
      assert entity.key == nil
      assert {:ok, %{key: "X-1"}} = update_entity(user, entity, %{key: " x-1 "})

      # `entity` is older than the key, as in a page that was opened before
      for key <- ["X-2", nil, ""] do
        assert {:error, changeset} = update_entity(user, entity, %{key: key})
        assert "cannot be changed" in errors_on(changeset).key
      end

      assert {:ok, %{key: "X-1", name: "New"}} =
               update_entity(user, entity, %{key: "x-1", name: "New"})
    end
  end

  test "a key is unique per organisation and kind", %{user: user, organisation: organisation} do
    create_all(user, organisation, "X-1", [])
    # the same keys in another organisation
    create_all(user, organisation_fixture(user), "X-1", [])

    for entity <- create_all(user, organisation, nil, []) do
      assert {:error, changeset} = update_entity(user, entity, %{key: "x-1"})
      assert errors_on(changeset).key == ["is already used"]
    end
  end

  test "a key has a defined format", context do
    for key <- ["1-R", "-R", "R 1", "R_1", "Ü-1", "R-1\n2", String.duplicate("A", 21)] do
      assert {:error, changeset} = create_asset(context, key)
      assert errors_on(changeset).key != []
    end

    assert {:ok, %{key: "ISMS-2026-A"}} = create_asset(context, "isms-2026-a")
  end

  test "the number of a deleted entity is not suggested again", context do
    %{user: user, organisation: organisation} = context
    suggest = fn -> Keys.suggest(user, organisation.id, Asset) end

    assert suggest.() == "A-01"
    {:ok, asset} = create_asset(context, "A-7")
    assert suggest.() == "A-08"
    {:ok, _} = create_asset(context, "A-003")
    assert suggest.() == "A-08"

    Assets.delete_asset_by_id(user, asset.id)
    assert suggest.() == "A-08"

    # but a user or an import can enter it again
    assert {:ok, %{key: "A-7"}} = create_asset(context, "A-7")

    # other keys do not count
    for key <- ["B-99", "A-99-1", "A-X", "A-1234567890"],
        do: {:ok, _} = create_asset(context, key)

    assert suggest.() == "A-08"
  end

  test "an entity that is not valid does not use a number", context do
    %{user: user, organisation: organisation} = context
    assert {:error, _} = Assets.create_asset(user, organisation, %{}, auto_key: true)
    assert Keys.suggest(user, organisation.id, Asset) == "A-01"
  end

  test "suggestions are only for members", %{user: user, organisation: organisation} do
    viewer = user_fixture()
    membership_fixture(organisation, viewer, :viewer)
    create_all(user, organisation, nil, auto_key: true)

    assert Keys.suggest(viewer, organisation.id, Risk) == "R-02"
    assert Keys.suggest(user_fixture(), organisation.id, Risk) == nil
    assert Keys.suggest(user, organisation_fixture(user).id, Risk) == "R-01"
  end
end
