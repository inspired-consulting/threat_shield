defmodule ThreatShieldWeb.ComponentLive.ComponentDetails do
  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Organisations
  alias ThreatShield.Accounts.User
  use ThreatShieldWeb, :live_view

  alias ThreatShield.Scope
  alias ThreatShield.Components
  alias ThreatShield.Components.Component
  import ThreatShieldWeb.Helpers, only: [add_breadcrumbs: 2, link_to: 1]

  @impl true
  def mount(%{"component_id" => id}, _session, socket) do
    %User{} = user = socket.assigns.current_user
    %Component{} = component = Components.get_component!(user, id)

    %Organisation{} =
      organisation = Organisations.get_organisation!(user, component.organisation.id)

    socket
    |> assign(:current_tab, :assets)
    |> assign_component(component)
    |> assign(:organisation, organisation)
    |> assign(:membership, Organisation.get_membership(organisation, user))
    |> assign(:attributes, Component.attributes())
    |> assign(:scope, Scope.for_component(user, organisation, component))
    |> ok()
  end

  defp assign_component(socket, component) do
    all = component.organisation.components

    socket
    |> assign(:component, component)
    |> assign(:component_path, Component.path(component, all))
    |> assign(
      :components,
      Components.list_components(socket.assigns.current_user, component.organisation)
    )
  end

  @impl true
  def handle_params(params, url, socket) do
    socket
    |> add_breadcrumbs(url)
    |> apply_action(socket.assigns.live_action, params)
    |> noreply()
  end

  defp apply_action(socket, :show, _params) do
    socket
    |> assign(:page_title, "Show System")
  end

  defp apply_action(socket, :edit_component, _params) do
    socket
    |> assign(:page_title, "Edit System")
  end

  # events and notifications

  @impl true
  def handle_info(
        {ThreatShieldWeb.ComponentLive.ComponentForm, {:saved, _component}},
        socket
      ) do
    user = socket.assigns.current_user
    # It is this component, or a new part of it.
    component = Components.get_component!(user, socket.assigns.component.id)
    organisation = Organisations.get_organisation!(user, component.organisation_id)

    {:noreply,
     socket
     |> assign_component(component)
     |> assign(organisation: organisation)
     |> assign(scope: Scope.for_component(user, organisation, component))
     |> assign(page_title: "Show System")}
  end

  @impl true
  def handle_info({ThreatShieldWeb.AssetLive.AssetForm, {:saved, asset}}, socket) do
    stale_component = socket.assigns.component
    updated_component = %{stale_component | assets: stale_component.assets ++ [asset]}

    {:noreply,
     socket |> assign(component: updated_component) |> assign(page_title: "Show System")}
  end

  @impl true
  def handle_info({ThreatShieldWeb.ThreatLive.ThreatForm, {:saved, threat}}, socket) do
    stale_component = socket.assigns.component
    updated_component = %{stale_component | threats: stale_component.threats ++ [threat]}

    {:noreply,
     socket |> assign(component: updated_component) |> assign(page_title: "Show System")}
  end

  @impl true
  def handle_event("delete", %{"component_id" => id}, socket) do
    current_user = socket.assigns.current_user

    {1, [_component | _]} = Components.delete_component_by_id!(current_user, id)

    # back to the component above, if there is one
    to =
      case socket.assigns.component_path do
        [] -> link_to(socket.assigns.organisation)
        path -> link_to(List.last(path))
      end

    {:noreply, push_navigate(socket, to: to)}
  end

  @impl true
  def handle_event("switch_tab", %{"tab" => tab}, socket) do
    socket
    |> assign(current_tab: String.to_existing_atom(tab))
    |> noreply()
  end
end
