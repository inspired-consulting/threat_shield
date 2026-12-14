defmodule ThreatShieldWeb.ComponentLive.ComponentsList do
  use ThreatShieldWeb, :live_component

  alias ThreatShield.Components
  alias ThreatShield.Components.Component
  alias ThreatShield.Accounts.Organisation

  @moduledoc """
  This component renders a list of components for a given organisation.
  It also provides a button to create a new component in a modal dialog.
  """

  @impl true
  def render(assigns) do
    ~H"""
    <div class="components" id="components">
      <div class="px-8 py-6 bg-white rounded-lg shadow">
        <.stacked_list_header>
          <:name>
            <span class="text-gray-700 inline-block">
              <Icons.component_icon class="w-5 h-5" />
            </span>
            {dgettext("systems", "Systems")}
          </:name>

          <:subtitle>
            {dgettext("systems", "System: short description")}
          </:subtitle>

          <:buttons>
            <.link
              :if={may?(@scope, :create_component)}
              phx-click="open-create-component-modal"
              phx-target={@myself}
            >
              <.button_primary>
                <.icon name="hero-pencil" class="mr-1 mb-1" />{dgettext("systems", "New System")}
              </.button_primary>
            </.link>
          </:buttons>
        </.stacked_list_header>
        <.stacked_list
          :if={not Enum.empty?(@components)}
          id={"components_for_#{@scope.id}"}
          rows={@components}
          row_click={
            fn component ->
              JS.navigate(~p"/organisations/#{@scope.organisation.id}/components/#{component.id}")
            end
          }
        >
          <:col :let={component}>
            <.entity_key entity={component} /> {component.name}
            <p class="text-gray-500 text-xs font-normal">
              {component.threats |> Enum.count()}<span> Threats</span>
              <span>•</span>
              {component.assets |> Enum.count()}<span> Assets</span>
            </p>
          </:col>
          <:col :let={component}>{component.description}</:col>
        </.stacked_list>

        <p :if={Enum.empty?(@scope.organisation.components)} class="mt-4">
          There are no systems associated with this organisation. Please add them manually.
        </p>
      </div>
      <.modal
        :if={assigns[:show_modal] == true}
        id="create-component-modal"
        show
        on_cancel={JS.navigate(@origin)}
      >
        <.live_component
          module={ThreatShieldWeb.ComponentLive.ComponentForm}
          id={:new}
          parent_id={@id}
          title={dgettext("systems", "New System")}
          action={:new_component}
          organisation={@scope.organisation}
          current_user={@scope.user}
          attributes={Component.attributes()}
          component={prepare_component(assigns)}
          patch={@origin}
        />
      </.modal>
    </div>
    """
  end

  # lifecycle and events

  @impl true
  def update(%{added_component: component}, socket) do
    old_components = socket.assigns[:components] || []

    # reload to resolve associations
    component = Components.get_component!(socket.assigns.scope.user, component.id)

    socket
    |> assign(:show_modal, false)
    |> assign(:components, old_components ++ [component])
    |> ok()
  end

  @impl true
  def update(assigns, socket) do
    socket
    |> assign(assigns)
    |> ok()
  end

  @impl true
  def handle_event("open-create-component-modal", _params, socket) do
    socket
    |> assign(:show_modal, true)
    |> noreply()
  end

  # internal

  defp prepare_component(%{organisation: %Organisation{} = org}) do
    %Component{organisation: org, organisation_id: org.id}
  end

  defp prepare_component(_other), do: %Component{}
end
