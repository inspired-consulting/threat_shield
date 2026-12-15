defmodule ThreatShieldWeb.MitigationLive.MitigationsList do
  use ThreatShieldWeb, :live_component

  alias ThreatShield.AI
  alias ThreatShield.Mitigations
  alias ThreatShield.Mitigations.Mitigation
  alias ThreatShield.Owner
  alias ThreatShield.Risks.Risk
  alias ThreatShield.Scope
  alias ThreatShieldWeb.AiSuggestions

  import ThreatShieldWeb.Helpers, only: [link_to: 1]
  import ThreatShieldWeb.Labels, only: [risk_label: 1, not_linked?: 1]

  @moduledoc """
  The mitigations of a risk (assign `:risk`), or of the organisation of the scope.
  """

  @impl true
  def render(assigns) do
    ~H"""
    <div class="mitigations" id="mitigations">
      <div class="mt-4 px-8 py-6 bg-white rounded-lg shadow-sm">
        <.stacked_list_header>
          <:name>
            <span class="text-gray-700 inline-block">
              <Icons.mitigation_icon class="w-5 h-5" />
            </span>
            {dgettext("mitigations", "Mitigations")}
          </:name>

          <:subtitle>
            {dgettext(
              "mitigations",
              "Mitigations: short description"
            )}
          </:subtitle>

          <:buttons>
            <.link
              :if={may?(@scope, :create_mitigation)}
              phx-click="open-create-dialog"
              phx-target={@myself}
            >
              <.button_primary>
                <.icon name="hero-cursor-arrow-ripple" class="mr-1 mb-1" />{dgettext(
                  "mitigations",
                  "New Mitigation"
                )}
              </.button_primary>
            </.link>
            <.link :if={@risk}>
              <.button_magic
                :if={may?(@scope, :create_mitigation)}
                phx-click="suggest_mitigations"
                phx-target={@myself}
              >
                <.icon name="hero-sparkles" class="mr-1 mb-1" />{dgettext(
                  "mitigations",
                  "Suggest Mitigations"
                )}
              </.button_magic>
            </.link>
          </:buttons>
        </.stacked_list_header>
        <.stacked_list
          :if={not Enum.empty?(@mitigations)}
          id={"#{@id}_rows"}
          rows={@mitigations}
          row_click={fn mitigation -> JS.navigate(link_to(mitigation)) end}
        >
          <:col :let={mitigation}>
            <.entity_key entity={mitigation} /> {mitigation.name}
          </:col>
          <:col :let={mitigation}>
            <.mitigation_status_badge status={mitigation.status} light />
          </:col>
          <:col :let={mitigation}>
            <span :if={not_linked?(mitigation)} class="text-gray-500">
              {dgettext("common", "not linked")}
            </span>
            <span :if={not not_linked?(mitigation)}>{risk_label(mitigation)}</span>
          </:col>
          <:col :let={mitigation}>{mitigation.description}</:col>
          <:col :let={mitigation}>
            <p>{mitigation.due_date}</p>
            <p
              :if={Mitigation.overdue?(mitigation, @today)}
              class="text-red-700 text-xs font-semibold"
            >
              {dgettext("mitigations", "overdue")}
            </p>
            <p class="text-gray-500 text-xs">
              {Owner.label(mitigation) || dgettext("mitigations", "no owner")}
            </p>
          </:col>
        </.stacked_list>

        <p :if={Enum.empty?(@mitigations)} class="mt-4">
          There are no mitigations. Please add them manually or let suggest some from the AI assistant.
        </p>
      </div>
      <.modal
        :if={assigns[:show_create_dialog] == true}
        id="create-mitigation-modal"
        show
        on_cancel={JS.navigate(@origin)}
      >
        <.live_component
          module={ThreatShieldWeb.MitigationLive.MitigationForm}
          id={:new}
          scope={@scope}
          parent_id={@id}
          title={dgettext("mitigations", "New Mitigation")}
          action={:new_mitigation}
          mitigation={Mitigations.prepare_mitigation(@risk)}
          patch={@origin}
        />
      </.modal>
      <.modal
        :if={assigns[:show_suggest_dialog] == true}
        id="suggest-mitigations-modal"
        show
        on_cancel={JS.navigate(@origin)}
      >
        <.suggestions_dialog
          title={dgettext("mitigations", "Suggested Mitigations")}
          listener={@myself}
          scope={@scope}
          suggestions={assigns[:ai_suggestions]}
        />
      </.modal>
    </div>
    """
  end

  @impl true
  def update(%{added_mitigation: mitigation}, socket) do
    socket
    |> assign(:show_create_dialog, false)
    |> assign(:mitigations, socket.assigns.mitigations ++ [mitigation])
    |> ok()
  end

  def update(assigns, socket) do
    socket
    |> assign(:risk, nil)
    |> assign(assigns)
    |> assign(:today, Date.utc_today())
    |> load_mitigations()
    |> ok()
  end

  defp load_mitigations(%{assigns: %{mitigations: mitigations}} = socket)
       when is_list(mitigations),
       do: socket

  defp load_mitigations(socket) do
    %{scope: %Scope{user: user, organisation: organisation}, risk: risk} = socket.assigns

    mitigations =
      case risk do
        %Risk{} -> Mitigations.list_for_risk(user, risk)
        nil -> Mitigations.get_all_mitigations(user, organisation.id)
      end

    assign(socket, :mitigations, mitigations)
  end

  @impl true
  def handle_event("open-create-dialog", _params, socket) do
    socket
    |> assign(:show_create_dialog, true)
    |> noreply()
  end

  def handle_event("suggest_mitigations", _params, socket) do
    risk = socket.assigns.risk
    scope = socket.assigns.scope

    socket
    |> AiSuggestions.request(scope, fn -> AI.suggest_mitigations_for_risk(scope, risk) end)
    |> noreply()
  end

  def handle_event("apply_selection", params, socket) do
    %Scope{user: user} = socket.assigns.scope
    risk = socket.assigns.risk

    new_mitigations =
      for %{name: name, description: description} <- AiSuggestions.selected(socket, params) do
        {:ok, mitigation} =
          Mitigations.add_mitigation_with_name_and_description(user, risk, name, description)

        mitigation
      end

    socket
    |> assign(:show_suggest_dialog, false)
    |> assign(:mitigations, socket.assigns.mitigations ++ new_mitigations)
    |> noreply()
  end

  @impl true
  def handle_async(:ai_suggestions, result, socket) do
    socket
    |> AiSuggestions.handle_result(result)
    |> noreply()
  end
end
