defmodule ThreatShieldWeb.ThreatLive.ThreatsList do
  use ThreatShieldWeb, :live_component

  alias ThreatShield.AI
  alias ThreatShield.Scope
  alias ThreatShieldWeb.AiSuggestions

  alias ThreatShield.Threats
  alias ThreatShield.Threats.Threat
  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Components.Component

  import ThreatShieldWeb.Labels
  import ThreatShieldWeb.Helpers

  require Logger

  @moduledoc """
  This component renders a list of threats for a given component or for the organization.
  It also provides a button to create a new threat in a modal dialog.
  This component is designed to be used in different contexts,
  e.g. to list and add threats for organisations, components, and assets.
  """

  @impl true
  def render(%{id: _component_id} = assigns) do
    ~H"""
    <div class="threats">
      <div class="mt-4 px-8 py-6 bg-white rounded-lg shadow-sm">
        <.stacked_list_header>
          <:name>
            <span class="text-gray-800 inline-block">
              <Icons.threat_icon class="w-6 h-6" />
            </span>
            {dgettext("threats", "Threats")}
          </:name>

          <:subtitle>
            {dgettext("threats", "Threat: short description")}
          </:subtitle>

          <:buttons>
            <.link
              :if={may?(@scope, :create_threat)}
              phx-click="open-create-dialog"
              phx-target={@myself}
            >
              <.button_primary>
                <.icon name="hero-cursor-arrow-ripple" class="mr-1 mb-1" />{dgettext(
                  "threats",
                  "New Threat"
                )}
              </.button_primary>
            </.link>
            <.link>
              <.button_magic
                :if={may?(@scope, :create_threat)}
                phx-click="suggest_threats"
                phx-target={@myself}
              >
                <.icon name="hero-sparkles" class="mr-1 mb-1" />{dgettext(
                  "threats",
                  "Suggest Threats"
                )}
              </.button_magic>
            </.link>
          </:buttons>
        </.stacked_list_header>
        <.stacked_list
          :if={not Enum.empty?(@threats)}
          id={"threats_for_#{@scope.id}"}
          rows={@threats}
          row_click={fn threat -> JS.navigate(link_to(threat)) end}
        >
          <:col :let={threat}>
            <.entity_key entity={threat} /> {threat.name}
          </:col>
          <:col :let={threat}>
            <span :if={not_linked?(threat)} class="text-gray-500">
              {dgettext("common", "not linked")}
            </span>
            <span :if={not not_linked?(threat)}>{component_label(threat)}</span>
          </:col>
          <:col :let={threat}>
            {asset_label(threat)}
          </:col>
          <:col :let={threat} :if={@scope.component}>
            <span class="text-gray-500 text-xs">{origin_label(threat, @scope.component)}</span>
          </:col>
          <:col :let={threat}>{threat.description}</:col>
        </.stacked_list>

        <p :if={Enum.empty?(@threats)} class="mt-4">
          There are no threats. Please add them manually or let the AI assistant make some suggestions.
        </p>
      </div>

      <.modal
        :if={assigns[:show_create_dialog] == true}
        id="create-threat-modal"
        show
        on_cancel={JS.navigate(@origin)}
      >
        <.live_component
          module={ThreatShieldWeb.ThreatLive.ThreatForm}
          id={:new}
          parent_id={@id}
          action={:new_threat}
          title={dgettext("threats", "New Threat")}
          scope={@scope}
          component_options={components_of_organisation(@scope.organisation)}
          asset_options={assets_of_organisaton(@scope.organisation)}
          threat={prepare_threat(@scope)}
          patch={@origin}
        />
      </.modal>
      <.modal
        :if={assigns[:show_suggest_dialog] == true}
        id="suggest-threats-modal"
        show
        on_cancel={JS.navigate(@origin)}
      >
        <.suggestions_dialog
          title={dgettext("threats", "Suggested Threats")}
          listener={@myself}
          scope={@scope}
          suggestions={assigns[:ai_suggestions]}
        />
      </.modal>
    </div>
    """
  end

  # events

  @impl true
  def update(%{added_threat: threat}, socket) do
    old_threats = socket.assigns[:threats] || []

    socket
    |> assign(:show_create_dialog, false)
    |> assign(:threats, old_threats ++ [reload(socket.assigns.scope, threat)])
    |> ok()
  end

  @impl true
  def update(assigns, socket) do
    socket
    |> assign(assigns)
    |> load_and_filter_threats(assigns)
    |> ok()
  end

  @impl true
  def handle_event("open-create-dialog", _params, socket) do
    socket
    |> assign(:show_create_dialog, true)
    |> noreply()
  end

  @impl true
  def handle_event("suggest_threats", _params, socket) do
    scope = socket.assigns.scope

    socket
    |> AiSuggestions.request(scope, fn -> AI.suggest_threats(scope) end)
    |> noreply()
  end

  @impl true
  def handle_event("apply_selection", params, socket) do
    scope = %Scope{} = socket.assigns.scope

    new_threats =
      socket
      |> AiSuggestions.selected(params)
      |> Enum.map(fn s -> create_threat(scope, s) end)

    socket
    |> assign(:show_suggest_dialog, false)
    |> assign(:threats, socket.assigns.threats ++ new_threats)
    |> noreply()
  end

  @impl true
  def handle_async(:ai_suggestions, result, socket) do
    socket
    |> AiSuggestions.handle_result(result)
    |> noreply()
  end

  # internal

  defp load_and_filter_threats(socket, %{threats: threats}) when is_list(threats) do
    Logger.debug("Threats already provided by caller")
    socket
  end

  defp load_and_filter_threats(socket, %{scope: %Scope{user: user, organisation: org} = scope}) do
    threats =
      case scope do
        %Scope{component: %Component{} = component} ->
          Threats.list_for_component(user, component)

        _ ->
          Threats.list_threats(user, org)
      end

    socket
    |> assign(threats: threats)
  end

  defp components_of_organisation(%Organisation{} = organisation) do
    Organisation.list_component_options(organisation)
  end

  defp assets_of_organisaton(%Organisation{} = organisation) do
    Organisation.list_asset_options(organisation)
  end

  # A new threat in the list of a component or an asset is linked to it.
  defp prepare_threat(%Scope{} = scope) do
    %Threat{
      components: if(scope.component, do: [scope.component], else: []),
      assets: if(scope.asset, do: [scope.asset], else: [])
    }
  end

  defp create_threat(scope, %{name: name, description: desc}) do
    {:ok, threat} = Threats.add_threat_with_name_and_description(scope, name, desc)
    reload(scope, threat)
  end

  # with the associations, and on the page of a component with the origins
  defp reload(%Scope{user: user, component: %Component{} = component}, threat) do
    Enum.find(Threats.list_for_component(user, component), &(&1.id == threat.id)) ||
      Threats.get_threat!(user, threat.id)
  end

  defp reload(%Scope{user: user}, threat), do: Threats.get_threat!(user, threat.id)
end
