defmodule ThreatShieldWeb.AiSuggestionsLiveTest do
  @moduledoc """
  Tests the AI suggestion flow of the list components: request suggestions,
  select one in the dialog, and create the entity.

  The OpenAI client is replaced by `ThreatShield.OpenAIStub`.
  """
  use ThreatShieldWeb.ConnCase

  import Phoenix.LiveViewTest

  alias ThreatShield.AssetsFixtures
  alias ThreatShield.OrganisationsFixtures
  alias ThreatShield.RisksFixtures
  alias ThreatShield.ThreatsFixtures

  alias ThreatShield.Repo
  alias ThreatShield.Components
  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Mitigations.Mitigation
  alias ThreatShield.Risks.Risk
  alias ThreatShield.Threats.Threat

  @moduletag :capture_log

  setup :register_and_log_in_user

  setup %{user: user} do
    organisation = OrganisationsFixtures.organisation_fixture(user)

    {:ok, component} =
      Components.create_component(user, organisation, %{
        name: "Web shop",
        description: "Sells products",
        attributes: %{}
      })

    asset = AssetsFixtures.asset_fixture(user, organisation, %{component_ids: [component.id]})

    threat =
      ThreatsFixtures.threat_fixture(user, organisation, %{
        component_ids: [component.id],
        asset_ids: [asset.id]
      })

    risk = RisksFixtures.risk_fixture(user, threat.id)

    %{organisation: organisation, component: component, asset: asset, threat: threat, risk: risk}
  end

  # Requests suggestions, waits for the dialog, and applies the first suggestion.
  defp suggest_and_apply(view, entities) do
    view |> element(~s([phx-click="suggest_#{entities}"])) |> render_click()

    html = render_async(view)
    assert html =~ "Suggestion 1"
    assert html =~ "Description 2"

    view
    |> element("#suggest-#{entities}-modal form")
    |> render_submit(%{"selected_suggestions" => ["Suggestion 1"]})
  end

  defp switch_tab(view, tab), do: render_hook(view, "switch_tab", %{"tab" => tab})

  defp linked(Threat, name),
    do: Threat |> Repo.get_by!(name: name) |> Repo.preload([:components, :assets])

  defp linked(Asset, name), do: Asset |> Repo.get_by!(name: name) |> Repo.preload(:components)

  test "threats for an organisation", %{conn: conn, organisation: organisation} do
    {:ok, view, _html} = live(conn, ~p"/organisations/#{organisation.id}")
    switch_tab(view, "threats")

    html = suggest_and_apply(view, "threats")

    assert html =~ "Suggestion 1"
    refute html =~ "Suggestion 2"

    assert %Threat{description: "Description 1", components: [], assets: []} =
             threat = linked(Threat, "Suggestion 1")

    assert threat.organisation_id == organisation.id
    refute Repo.get_by(Threat, name: "Suggestion 2")
  end

  test "threats for a component", %{conn: conn, organisation: organisation, component: component} do
    {:ok, view, _html} =
      live(conn, ~p"/organisations/#{organisation.id}/components/#{component.id}")

    switch_tab(view, "threats")

    assert suggest_and_apply(view, "threats") =~ "Suggestion 1"

    threat = linked(Threat, "Suggestion 1")
    assert threat.organisation_id == organisation.id
    assert Enum.map(threat.components, & &1.id) == [component.id]
    assert threat.assets == []
  end

  test "threats for an asset", %{conn: conn, organisation: organisation, asset: asset} do
    {:ok, view, _html} = live(conn, ~p"/organisations/#{organisation.id}/assets/#{asset.id}")

    assert suggest_and_apply(view, "threats") =~ "Suggestion 1"

    threat = linked(Threat, "Suggestion 1")
    assert threat.organisation_id == organisation.id
    assert Enum.map(threat.assets, & &1.id) == [asset.id]
    assert threat.components == []
  end

  test "assets for an organisation and for a component",
       %{conn: conn, organisation: organisation, component: component} do
    {:ok, view, _html} = live(conn, ~p"/organisations/#{organisation.id}")
    switch_tab(view, "assets")

    assert suggest_and_apply(view, "assets") =~ "Suggestion 1"

    assert %Asset{description: "Description 1", components: []} =
             asset = linked(Asset, "Suggestion 1")

    assert asset.organisation_id == organisation.id
    Repo.delete!(asset)

    {:ok, view, _html} =
      live(conn, ~p"/organisations/#{organisation.id}/components/#{component.id}")

    switch_tab(view, "assets")

    assert suggest_and_apply(view, "assets") =~ "Suggestion 1"

    asset = linked(Asset, "Suggestion 1")
    assert asset.organisation_id == organisation.id
    assert Enum.map(asset.components, & &1.id) == [component.id]
  end

  test "risks for a threat", %{conn: conn, organisation: organisation, threat: threat} do
    {:ok, view, _html} = live(conn, ~p"/organisations/#{organisation.id}/threats/#{threat.id}")

    assert suggest_and_apply(view, "risks") =~ "Suggestion 1"

    assert %Risk{description: "Description 1"} = risk = Repo.get_by!(Risk, name: "Suggestion 1")
    assert risk.threat_id == threat.id
  end

  test "mitigations for a risk",
       %{conn: conn, organisation: organisation, threat: threat, risk: risk} do
    {:ok, view, _html} =
      live(conn, ~p"/organisations/#{organisation.id}/threats/#{threat.id}/risks/#{risk.id}")

    assert suggest_and_apply(view, "mitigations") =~ "Suggestion 1"

    assert %Mitigation{description: "Description 1", status: :open} =
             mitigation = Repo.get_by!(Mitigation, name: "Suggestion 1")

    assert [linked] = Repo.preload(mitigation, :risks).risks
    assert linked.id == risk.id
    assert mitigation.key == "M-01"
  end

  describe "a failed request" do
    setup %{conn: conn, organisation: organisation} do
      path = ~p"/organisations/#{organisation.id}"
      {:ok, view, _html} = live(conn, path)
      switch_tab(view, "threats")

      %{view: view, path: path}
    end

    test "an error from OpenAI closes the dialog with a message", %{view: view, path: path} do
      Application.put_env(:threat_shield, :open_ai_stub_result, {:error, :timeout})
      on_exit(fn -> Application.delete_env(:threat_shield, :open_ai_stub_result) end)

      view |> element(~s([phx-click="suggest_threats"])) |> render_click()

      flash = assert_redirect(view, path, 1000)
      assert flash["error"] =~ "could not create suggestions"
    end

    test "an unexpected response closes the dialog with a message", %{view: view, path: path} do
      Application.put_env(:threat_shield, :open_ai_stub_result, {:ok, %{choices: []}})
      on_exit(fn -> Application.delete_env(:threat_shield, :open_ai_stub_result) end)

      view |> element(~s([phx-click="suggest_threats"])) |> render_click()

      flash = assert_redirect(view, path, 1000)
      assert flash["error"] =~ "could not create suggestions"
    end

    test "an exceeded quota closes the dialog with a message", %{conn: conn, path: path} do
      Repo.update_all(Organisation, set: [quotas: %{"ai_requests_per_month" => 0}])

      {:ok, view, _html} = live(conn, path)
      switch_tab(view, "threats")

      view |> element(~s([phx-click="suggest_threats"])) |> render_click()

      flash = assert_redirect(view, path, 1000)
      assert flash["error"] =~ "quota for AI suggestions is exceeded"
    end
  end

  test "a viewer who sends the event gets a message, and OpenAI is not called",
       %{conn: conn, user: user, organisation: organisation} do
    Application.put_env(:threat_shield, :open_ai_stub_listener, self())
    on_exit(fn -> Application.delete_env(:threat_shield, :open_ai_stub_listener) end)

    path = ~p"/organisations/#{organisation.id}"
    {:ok, view, _html} = live(conn, path)
    switch_tab(view, "threats")

    # the page is open when the role changes, so the button is still there
    Repo.get_by!(ThreatShield.Accounts.Membership, user_id: user.id)
    |> Ecto.Changeset.change(role: :viewer)
    |> Repo.update!()

    view |> element(~s([phx-click="suggest_threats"])) |> render_click()

    {_path, flash} = assert_redirect(view, 1000)
    assert flash["error"] =~ "not allowed to request AI suggestions"
    refute_received {:open_ai_request, _}
  end

  test "the forms show examples without a request to OpenAI",
       %{conn: conn, organisation: organisation} do
    Application.put_env(:threat_shield, :open_ai_stub_listener, self())
    on_exit(fn -> Application.delete_env(:threat_shield, :open_ai_stub_listener) end)

    {:ok, _view, html} = live(conn, ~p"/organisations/new")
    assert html =~ "e.g. financial services, health care"

    {:ok, view, _html} = live(conn, ~p"/organisations/#{organisation.id}")
    html = view |> element(~s([phx-click="open-create-component-modal"])) |> render_click()
    assert html =~ "e.g. PostgreSQL, MySQL"

    refute_received {:open_ai_request, _}
  end

  test "applying without a selection creates nothing", %{conn: conn, organisation: organisation} do
    {:ok, view, _html} = live(conn, ~p"/organisations/#{organisation.id}")
    switch_tab(view, "threats")

    view |> element(~s([phx-click="suggest_threats"])) |> render_click()
    render_async(view)

    html = view |> element("#suggest-threats-modal form") |> render_submit(%{})

    refute html =~ "Suggestion 1"
    refute Repo.get_by(Threat, name: "Suggestion 1")
  end
end
