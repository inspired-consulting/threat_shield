defmodule ThreatShieldWeb.ComponentLive.ComponentsList do
  use ThreatShieldWeb, :live_component

  alias ThreatShield.Components
  alias ThreatShield.Components.Component

  @moduledoc """
  Lists the systems of an organisation, or the parts of a component as a tree. It also
  provides a button to create a new system or part in a modal dialog.

  `components` are all components of the organisation, see `Components.list_components/2`.
  With `parent`, the list shows the parts of this component.
  """

  @impl true
  def render(assigns) do
    assigns =
      assign(assigns,
        rows: rows(assigns.components, assigns.parent),
        parts: Enum.frequencies_by(assigns.components, & &1.parent_id)
      )

    ~H"""
    <div class="components" id="components">
      <div class="px-8 py-6 bg-white rounded-lg shadow-sm">
        <.stacked_list_header>
          <:name>
            <span class="text-gray-700 inline-block">
              <Icons.component_icon class="w-5 h-5" />
            </span>
            {if @parent, do: dgettext("systems", "Parts"), else: dgettext("systems", "Systems")}
          </:name>

          <:subtitle>
            {if @parent,
              do: dgettext("systems", "Parts: short description"),
              else: dgettext("systems", "System: short description")}
          </:subtitle>

          <:buttons>
            <.link
              :if={may?(@scope, :create_component)}
              phx-click="open-create-component-modal"
              phx-target={@myself}
            >
              <.button_primary>
                <.icon name="hero-pencil" class="mr-1 mb-1" />{new_label(@parent)}
              </.button_primary>
            </.link>
          </:buttons>
        </.stacked_list_header>
        <.stacked_list
          :if={@rows != []}
          id={"components_for_#{@scope.id}"}
          rows={@rows}
          row_click={
            fn {component, _depth} ->
              JS.navigate(~p"/organisations/#{@scope.organisation.id}/components/#{component.id}")
            end
          }
        >
          <:col :let={{component, depth}}>
            <div style={"padding-left: #{depth * 1.5}rem"}>
              <.entity_key entity={component} /> {component.name}
              <p class="text-gray-500 text-xs font-normal">
                {Component.kind_label(component)}
                <span>•</span>
                {component.threats |> Enum.count()}<span> Threats</span>
                <span>•</span>
                {component.assets |> Enum.count()}<span> Assets</span>
                <span :if={@parent == nil}>
                  <span>•</span> {Map.get(@parts, component.id, 0)}<span> Parts</span>
                </span>
              </p>
            </div>
          </:col>
          <:col :let={{component, _depth}}>{component.description}</:col>
        </.stacked_list>

        <p :if={@rows == []} class="mt-4">
          {if @parent,
            do: dgettext("systems", "This component has no parts."),
            else: dgettext("systems", "There are no systems in this organisation.")}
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
          title={new_label(@parent)}
          action={:new_component}
          organisation={@scope.organisation}
          current_user={@scope.user}
          attributes={Component.attributes()}
          component={new_component(@scope, @parent)}
          patch={@origin}
        />
      </.modal>
    </div>
    """
  end

  # The systems, or the tree below the parent
  defp rows(components, nil), do: for({c, 0} <- Component.tree(components, nil), do: {c, 0})
  defp rows(components, %Component{id: id}), do: Component.tree(components, id)

  defp new_label(nil), do: dgettext("systems", "New System")
  defp new_label(_parent), do: dgettext("systems", "New part")

  defp new_component(scope, parent) do
    %Component{
      organisation: scope.organisation,
      organisation_id: scope.organisation.id,
      parent_id: parent && parent.id
    }
  end

  # lifecycle and events

  @impl true
  def update(%{added_component: component}, socket) do
    old_components = socket.assigns[:components] || []

    # reload to resolve associations
    component = Components.get_component!(socket.assigns.scope.user, component.id)

    socket
    |> assign(:show_modal, false)
    |> assign(:components, Enum.reject(old_components, &(&1.id == component.id)) ++ [component])
    |> ok()
  end

  @impl true
  def update(assigns, socket) do
    socket
    |> assign(:parent, nil)
    |> assign(assigns)
    |> ok()
  end

  @impl true
  def handle_event("open-create-component-modal", _params, socket) do
    socket
    |> assign(:show_modal, true)
    |> noreply()
  end
end
