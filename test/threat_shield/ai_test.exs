defmodule ThreatShield.AITest do
  use ThreatShield.DataCase

  alias ThreatShield.AccountsFixtures
  alias ThreatShield.AssetsFixtures
  alias ThreatShield.MitigationsFixtures
  alias ThreatShield.OrganisationsFixtures
  alias ThreatShield.RisksFixtures
  alias ThreatShield.ThreatsFixtures

  alias ThreatShield.AI
  alias ThreatShield.Scope
  alias ThreatShield.{Assets, Organisations, Risks, Components, Threats}
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Mitigations.Mitigation
  alias ThreatShield.Risks.Risk
  alias ThreatShield.Threats.Threat

  setup do
    Application.put_env(:threat_shield, :open_ai_stub_listener, self())
    on_exit(fn -> Application.delete_env(:threat_shield, :open_ai_stub_listener) end)

    user = AccountsFixtures.user_fixture()
    organisation = OrganisationsFixtures.organisation_fixture(user, %{name: "ACME"})

    {:ok, component} =
      Components.create_component(user, organisation, %{
        name: "Web shop",
        description: "Sells products",
        attributes: %{"Database" => "Postgres"}
      })

    asset =
      AssetsFixtures.asset_fixture(user, organisation, %{
        name: "Customer data",
        component_ids: [component.id]
      })

    threat =
      ThreatsFixtures.threat_fixture(user, organisation, %{
        name: "Data theft",
        component_ids: [component.id],
        asset_ids: [asset.id]
      })

    risk = RisksFixtures.risk_fixture(user, threat.id, %{name: "Fine by the authority"})
    MitigationsFixtures.mitigation_fixture(user, risk, %{name: "Encrypt the database"})

    %{
      user: user,
      organisation: organisation,
      component: component,
      asset: asset,
      threat: threat,
      risk: risk
    }
  end

  defp prompts() do
    assert_received {:open_ai_request,
                     [
                       %{role: "system", content: system_prompt},
                       %{role: "user", content: user_prompt}
                     ]}

    {system_prompt, user_prompt}
  end

  test "run_task/2 records the usage and refuses a request above the quota",
       %{user: user, organisation: organisation} do
    organisation = Organisations.get_organisation!(user, organisation.id)
    scope = Scope.for(user, organisation)

    assert {:ok, :done} = AI.run_task(scope, fn -> :done end)

    assert ThreatShield.Quotas.QuotaManager.get_usage(organisation, "ai_requests_per_month") ==
             1.0

    ThreatShield.Repo.update_all(ThreatShield.Accounts.Organisation,
      set: [quotas: %{"ai_requests_per_month" => 1}]
    )

    organisation = Organisations.get_organisation!(user, organisation.id)
    assert {:error, :quota_exceeded} = AI.run_task(Scope.for(user, organisation), fn -> :done end)
  end

  test "run_task/2 refuses a viewer and a user of another organisation",
       %{user: user, organisation: organisation} do
    organisation = Organisations.get_organisation!(user, organisation.id)
    viewer = AccountsFixtures.user_fixture()
    ThreatShield.MembersFixtures.membership_fixture(organisation, viewer, :viewer)
    stranger = AccountsFixtures.user_fixture()

    for other <- [viewer, stranger] do
      # with the membership of the owner, as if the role was changed after the page was opened
      scope = %{Scope.for(user, organisation) | user: other}

      assert {:error, :not_allowed} = AI.run_task(scope, fn -> flunk("must not run") end)
    end

    assert ThreatShield.Quotas.QuotaManager.get_usage(organisation, "ai_requests_per_month") ==
             0.0
  end

  describe "a failed request" do
    setup do
      on_exit(fn -> Application.delete_env(:threat_shield, :open_ai_stub_result) end)
    end

    @describetag :capture_log

    for {name, result, reason} <- [
          {"refused", {:error, %{"error" => %{"code" => "invalid_api_key"}}},
           %{"error" => %{"code" => "invalid_api_key"}}},
          {"connection", {:error, :econnrefused}, :econnrefused},
          {"no choices", {:ok, %{choices: []}}, :unexpected_response},
          {"no JSON", {:ok, %{choices: [%{"message" => %{"content" => "Sorry"}}]}},
           :unexpected_response},
          {"no content", {:ok, %{choices: [%{"message" => %{"content" => nil}}]}},
           :unexpected_response},
          {"other JSON", {:ok, %{choices: [%{"message" => %{"content" => ~s({"a": 1})}}]}},
           :unexpected_response}
        ] do
      test "returns an error: #{name}", %{user: user, organisation: organisation} do
        Application.put_env(
          :threat_shield,
          :open_ai_stub_result,
          unquote(Macro.escape(result))
        )

        organisation = Organisations.get_organisation!(user, organisation.id)

        assert AI.suggest_assets(Scope.for(user, organisation)) ==
                 {:error, unquote(Macro.escape(reason))}
      end
    end

    test "an incomplete item is left out", %{user: user, organisation: organisation} do
      content = ~s({"assets": [{"name": "A"}, {"name": "B", "description": "C"}]})
      result = {:ok, %{choices: [%{"message" => %{"content" => content}}]}}
      Application.put_env(:threat_shield, :open_ai_stub_result, result)

      organisation = Organisations.get_organisation!(user, organisation.id)
      assert [%Asset{name: "B"}] = AI.suggest_assets(Scope.for(user, organisation))
    end
  end

  test "suggest_assets/1 for an organisation", %{user: user, organisation: organisation} do
    organisation = Organisations.get_organisation!(user, organisation.id)

    assert [%Asset{name: "Suggestion 1", description: "Description 1"}, %Asset{}] =
             AI.suggest_assets(Scope.for(user, organisation))

    {system_prompt, user_prompt} = prompts()

    assert system_prompt =~ ~s(You are a threat modelling assistant at "ACME".)

    assert system_prompt =~
             ~s(The name of the component is "Web shop". It is a software component. It is a system.)

    assert user_prompt =~ ~s({"assets": [{"name": _, "description": _}, _ ]})
    assert user_prompt =~ "I already know about the following assets:\n\nCustomer data"

    assert user_prompt =~
             "Please suggest five additional assets that are different from the existing ones.\n"
  end

  test "suggest_assets/1 for a component", %{
    user: user,
    organisation: organisation,
    component: component
  } do
    organisation = Organisations.get_organisation!(user, organisation.id)
    component = Components.get_component!(user, component.id)

    assert [%Asset{}, %Asset{}] =
             AI.suggest_assets(Scope.for(user, organisation, component: component))

    {_system_prompt, user_prompt} = prompts()

    assert user_prompt =~ "Assets are valuable resources or data for a particular component"
    assert user_prompt =~ "Customer data"
    assert user_prompt =~ ~s(The assets should be specific to the software component "Web shop".)
  end

  test "suggest_threats/1 for an organisation, a component, and an asset",
       %{user: user, organisation: organisation, component: component, asset: asset} do
    organisation = Organisations.get_organisation!(user, organisation.id)
    component = Components.get_component!(user, component.id)
    asset = Assets.get_asset!(user, asset.id)

    assert [%Threat{name: "Suggestion 1"}, %Threat{}] =
             AI.suggest_threats(Scope.for(user, organisation))

    {_system_prompt, user_prompt} = prompts()
    assert user_prompt =~ ~s({"threats": [)
    assert user_prompt =~ "I already know about the following threats:\n\nData theft"
    refute user_prompt =~ "should be specific"

    assert [%Threat{}, %Threat{}] =
             AI.suggest_threats(Scope.for(user, organisation, component: component))

    {_system_prompt, user_prompt} = prompts()
    assert user_prompt =~ ~s(The threats should be specific to the software component "Web shop".)

    assert [%Threat{}, %Threat{}] =
             AI.suggest_threats(Scope.for(user, organisation, asset: asset))

    {_system_prompt, user_prompt} = prompts()
    assert user_prompt =~ "The threats should be specific to the asset 'Customer data'"

    assert [%Threat{}, %Threat{}] =
             AI.suggest_threats(Scope.for(user, organisation, component: component, asset: asset))

    {_system_prompt, user_prompt} = prompts()
    assert user_prompt =~ ~s(component "Web shop" and the asset 'Customer data'.)

    asset = %{asset | classification: :confidential, confidentiality: 5, availability: 2}
    AI.suggest_threats(Scope.for(user, organisation, asset: asset))

    {_system_prompt, user_prompt} = prompts()

    assert user_prompt =~
             "the asset 'Customer data' (classification confidential; " <>
               "protection need: confidentiality very high, availability low)."
  end

  test "suggest_risks_for_threat/2", %{user: user, organisation: organisation, threat: threat} do
    organisation = Organisations.get_organisation!(user, organisation.id)
    threat = Threats.get_threat!(user, threat.id)

    assert [%Risk{name: "Suggestion 1"}, %Risk{}] =
             AI.suggest_risks_for_threat(Scope.for(user, organisation), threat)

    {system_prompt, user_prompt} = prompts()

    assert system_prompt =~ ~s(at "ACME")
    assert user_prompt =~ ~s({"risks": [)
    assert user_prompt =~ "I already know about the following risks:\n\nFine by the authority"
    assert user_prompt =~ ~s(The risks should relate exclusively to the threat "Data theft".)
  end

  test "suggest_mitigations_for_risk/2", %{user: user, organisation: organisation, risk: risk} do
    organisation = Organisations.get_organisation!(user, organisation.id)
    risk = Risks.get_risk!(user, risk.id)

    assert [%Mitigation{name: "Suggestion 1"}, %Mitigation{}] =
             AI.suggest_mitigations_for_risk(Scope.for(user, organisation), risk)

    {_system_prompt, user_prompt} = prompts()

    assert user_prompt =~ ~s({"mitigations": [)

    assert user_prompt =~
             "I already know about the following mitigations:\n\nEncrypt the database"

    assert user_prompt =~
             ~s(exclusively to the risk "Fine by the authority" and the threat "Data theft".)

    assert user_prompt =~
             ~s(The relevant components in this context are: the software component "Web shop".)
  end
end
