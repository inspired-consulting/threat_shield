defmodule ThreatShieldWeb.AssetLive.AssetDetails do
  use ThreatShieldWeb, :live_view

  alias ThreatShield.{Assets, Threats}
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Owner
  alias ThreatShieldWeb.AssetLive.AssetForm

  import ThreatShieldWeb.ScopeUrlBinding

  import ThreatShield.Accounts.Organisation, only: [list_component_options: 1]

  import ThreatShieldWeb.Helpers, only: [add_breadcrumbs: 2, get_path_prefix: 1]

  @impl true
  def mount(%{"asset_id" => asset_id}, _session, socket) do
    current_user = socket.assigns.current_user
    asset = Assets.get_asset!(current_user, asset_id)
    threats = Threats.find_by_asset(current_user, asset)

    scope = asset_scope(current_user, asset)

    socket
    |> assign(scope: scope)
    |> assign(asset: asset)
    |> assign(threats: threats)
    |> assign(organisation: asset.organisation)
    |> assign(component_options: list_component_options(asset.organisation))
    |> assign(origin: asset_scope_to_url(scope))
    |> ok()
  end

  @impl true
  def handle_params(_params, url, socket) do
    socket
    |> add_breadcrumbs(url)
    |> assign(page_title: page_title(socket.assigns.live_action))
    |> noreply()
  end

  @impl true
  def handle_event("delete", %{"asset_id" => asset_id}, socket) do
    user = socket.assigns.current_user
    {1, [_asset]} = Assets.delete_asset_by_id(user, asset_id)

    socket
    |> push_navigate(to: get_path_prefix(socket.assigns))
    |> noreply()
  end

  @impl true
  def handle_info({ThreatShieldWeb.ThreatLive.ThreatForm, {:saved, _threat}}, socket) do
    stale_asset = %Asset{} = socket.assigns.asset

    user = socket.assigns.current_user
    asset = Assets.get_asset!(user, stale_asset.id)

    socket
    |> assign(asset: asset)
    |> assign(threats: Threats.find_by_asset(user, asset))
    |> noreply()
  end

  @impl true
  def handle_info(
        {ThreatShieldWeb.AssetLive.AssetForm, {:saved, asset}},
        socket
      ) do
    asset = Assets.get_asset!(socket.assigns.current_user, asset.id)

    socket
    |> assign(asset: asset)
    |> assign(organisation: asset.organisation)
    |> assign(page_title: "Show Asset")
    |> noreply()
  end

  defp page_title(:show), do: "Show Asset"
  defp page_title(:edit), do: "Edit Asset"
end
