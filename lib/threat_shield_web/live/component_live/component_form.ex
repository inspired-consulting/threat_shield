defmodule ThreatShieldWeb.ComponentLive.ComponentForm do
  use ThreatShieldWeb, :live_component

  import ThreatShieldWeb.FormHelpers

  alias ThreatShield.Components

  import ThreatShield.Components.Component, only: [attributes: 0]

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <.header>
        {@title}
      </.header>

      <p class="help-text">
        {dgettext("systems", "System: long description")}
      </p>

      <.simple_form
        for={@form}
        id="component-form"
        phx-target={@myself}
        phx-change="validate"
        phx-submit="save"
      >
        <.key_input field={@form[:key]} entity={@component} suggestion={@suggested_key} />
        <.input field={@form[:name]} type="text" label="Name" />
        <.input field={@form[:description]} type="text" label="Description" />
        <em>
          {dgettext(
            "common",
            "The more details you provide about context and purpose of this system, the better the suggestions can be."
          )}
        </em>
        <%= for attribute <- @attributes do %>
          <.input
            name={attribute.name}
            value={Map.get(@attribute_map, attribute.name, "")}
            type="text"
            label={attribute.name}
          />
          <em>e.g. {Enum.join(attribute.sample_values, ", ")}</em>
        <% end %>
        <:actions>
          <.button_primary phx-disable-with="Saving...">Save System</.button_primary>
        </:actions>
      </.simple_form>
    </div>
    """
  end

  @impl true
  def update(%{component: component} = assigns, socket) do
    attribute_map =
      case component.attributes do
        nil -> Map.new()
        map -> map
      end

    socket
    |> assign(assigns)
    |> assign_form_with_key(
      assigns.current_user,
      assigns.organisation.id,
      component,
      &Components.change_component/2
    )
    |> assign(:attribute_map, attribute_map)
    |> ok()
  end

  @impl true
  def handle_event("validate", %{"component" => component_params}, socket) do
    changeset =
      socket.assigns.component
      |> Components.change_component(component_params)
      |> Map.put(:action, :validate)

    {:noreply, assign_form(socket, changeset)}
  end

  def handle_event("save", %{"component" => component_params} = params, socket) do
    attributes = extract_attributes_from_params(params)

    save_component(
      socket,
      socket.assigns.action,
      Map.put(component_params, "attributes", attributes)
    )
  end

  defp extract_attributes_from_params(params) do
    attributes()
    |> Enum.map(fn d -> {d.name, Map.get(params, d.name, "")} end)
    |> Map.new()
  end

  defp save_component(socket, :edit_component, component_params) do
    user = socket.assigns.current_user

    result = Components.update_component(user, socket.assigns.component, component_params)

    socket
    |> handle_save_result(result, __MODULE__, "System updated successfully")
    |> noreply()
  end

  defp save_component(socket, :new_component, component_params) do
    user = socket.assigns.current_user
    organisation = socket.assigns.organisation

    result = Components.create_component(user, organisation, component_params)
    socket = handle_save_result(socket, result, __MODULE__, "System created successfully")

    with {:ok, component} <- result do
      notify_components_list(id: socket.assigns.parent_id, added_component: component)
    end

    noreply(socket)
  end

  defp notify_components_list(msg),
    do: send_update(self(), ThreatShieldWeb.ComponentLive.ComponentsList, msg)
end
