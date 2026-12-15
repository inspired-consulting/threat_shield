defmodule ThreatShieldWeb.MitigationLive.MitigationDetails do
  use ThreatShieldWeb, :live_view

  alias ThreatShield.Mitigations
  alias ThreatShield.Mitigations.Mitigation
  alias ThreatShield.Owner
  alias ThreatShield.Scope
  alias ThreatShield.Accounts.Organisation

  import ThreatShieldWeb.Helpers,
    only: [add_breadcrumbs: 2, get_path_prefix: 1, link_to: 1, link_to: 2]

  @impl true
  def mount(%{"mitigation_id" => mitigation_id} = _params, _session, socket) do
    user = socket.assigns.current_user

    socket
    |> assign_mitigation(Mitigations.get_mitigation!(user, mitigation_id))
    |> ok()
  end

  @impl true
  def handle_params(_, url, socket) do
    {:noreply,
     socket
     |> add_breadcrumbs(url)
     |> assign(:page_title, page_title(socket.assigns.live_action))}
  end

  @impl true
  def handle_event("delete", %{"mitigation_id" => id}, socket) do
    current_user = socket.assigns.current_user

    {1, [_mitigation | _]} = Mitigations.delete_mitigation_by_id!(current_user, id)

    {:noreply, push_navigate(socket, to: get_path_prefix(socket.assigns))}
  end

  @impl true
  def handle_info(
        {ThreatShieldWeb.MitigationLive.MitigationForm, {:saved, mitigation}},
        socket
      ) do
    mitigation = Mitigations.get_mitigation!(socket.assigns.current_user, mitigation.id)

    {:noreply,
     socket
     |> assign_mitigation(mitigation)
     |> assign(page_title: "Show Mitigation")}
  end

  defp assign_mitigation(socket, %Mitigation{organisation: organisation} = mitigation) do
    user = socket.assigns.current_user

    socket
    |> assign(mitigation: mitigation)
    |> assign(organisation: organisation)
    |> assign(membership: Organisation.get_membership(organisation, user))
    |> assign(scope: Scope.for(user, organisation))
    |> assign(origin: link_to(mitigation))
  end

  defp page_title(:show), do: "Show Mitigation"
  defp page_title(:edit_mitigation), do: "Edit Mitigation"
end
