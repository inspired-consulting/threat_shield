defmodule ThreatShieldWeb.AssetLive.AssetsList do
  use ThreatShieldWeb, :live_component

  alias ThreatShield.AI
  alias ThreatShield.Scope
  alias ThreatShieldWeb.AiSuggestions
  alias ThreatShield.Assets
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Owner
  alias ThreatShieldWeb.AssetLive.AssetForm

  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Components.Component

  import ThreatShieldWeb.Helpers, only: [link_to: 1]
  import ThreatShieldWeb.Labels, only: [component_label: 1, not_linked?: 1, origin_label: 2]

  require Logger

  attr :ai_suggestions, :map, default: %{}
  attr :scope, :any

  @impl true
  def render(assigns) do
    ~H"""
    <div class="assets" id="assets">
      <div class="mt-4 px-8 py-6 bg-white rounded-lg shadow-sm">
        <.stacked_list_header>
          <:name>
            <span class="text-gray-700 inline-block">
              <Icons.asset_icon class="w-6 h-6" />
            </span>
            {dgettext("assets", "Assets")}
          </:name>

          <:subtitle>
            {dgettext(
              "assets",
              "Asset: short description"
            )}
          </:subtitle>

          <:buttons>
            <.link
              :if={may?(@scope, :create_asset)}
              phx-click="open-create-dialog"
              phx-target={@myself}
            >
              <.button_primary>
                <.icon name="hero-cursor-arrow-ripple" class="mr-1 mb-1" />{dgettext(
                  "assets",
                  "New Asset"
                )}
              </.button_primary>
            </.link>
            <.link>
              <.button_magic
                :if={may?(@scope, :create_asset)}
                phx-click="suggest_assets"
                phx-target={@myself}
              >
                <.icon name="hero-sparkles" class="mr-1 mb-1" />{dgettext(
                  "assets",
                  "Suggest Assets"
                )}
              </.button_magic>
            </.link>
          </:buttons>
        </.stacked_list_header>
        <.stacked_list
          :if={not Enum.empty?(@assets)}
          id={"assets_for_org_#{@scope.organisation.id}"}
          rows={@assets}
          row_click={fn asset -> JS.navigate(link_to(asset)) end}
        >
          <:col :let={asset}>
            <.entity_key entity={asset} /> {asset.name}
            <p :if={is_list(asset.threats)} class="text-gray-500 text-xs font-normal">
              {asset.threats |> Enum.count()}<span> Threats</span>
            </p>
          </:col>
          <:col :let={asset}>
            <span :if={not_linked?(asset)} class="text-gray-500">
              {dgettext("common", "not linked")}
            </span>
            <span :if={not not_linked?(asset)}>{component_label(asset)}</span>
            <p :if={@scope.component} class="text-gray-500 text-xs">
              {origin_label(asset, @scope.component)}
            </p>
          </:col>
          <:col :let={asset}>{asset.description}</:col>
          <:col :let={asset}>
            <p>{Asset.classification_label(asset.classification)}</p>
            <p class="text-gray-500 text-xs">{Owner.label(asset)}</p>
            <p
              :if={ThreatShield.Review.due?(asset, @today)}
              class="text-red-700 text-xs font-semibold"
            >
              {dgettext("assets", "review overdue")}
            </p>
          </:col>
          <:col :let={asset}>
            <.criticality_badge
              value={Asset.protection_need(asset)}
              title={protection_title(asset)}
            />
          </:col>
        </.stacked_list>

        <p :if={Enum.empty?(@assets)} class="mt-4">
          There are no assets. Please add them manually.
        </p>
      </div>

      <.modal
        :if={assigns[:show_create_dialog] == true}
        id="create-asset-modal"
        show
        on_cancel={JS.navigate(@origin)}
      >
        <.live_component
          module={ThreatShieldWeb.AssetLive.AssetForm}
          id={:new}
          scope={@scope}
          parent_id={@id}
          title={dgettext("assets", "New Asset")}
          action={:new_asset}
          component_options={components_of_organisation(@scope.organisation)}
          asset={prepare_asset(assigns)}
          patch={@origin}
        />
      </.modal>
      <.modal
        :if={assigns[:show_suggest_dialog] == true}
        id="suggest-assets-modal"
        show
        on_cancel={JS.navigate(@origin)}
      >
        <.suggestions_dialog
          title={dgettext("assets", "Suggested Assets")}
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
  def update(%{added_asset: asset}, socket) do
    old_assets = socket.assigns[:assets] || []

    socket
    |> assign(:show_create_dialog, false)
    |> assign(:assets, old_assets ++ [reload(socket.assigns.scope, asset)])
    |> ok()
  end

  @impl true
  def update(assigns, socket) do
    socket
    |> assign(assigns)
    |> assign(today: Date.utc_today())
    |> load_and_filter_assets(assigns)
    |> ok()
  end

  @impl true
  @spec handle_event(<<_::80, _::_*32>>, any(), atom() | map()) :: {:noreply, any()}
  def handle_event("open-create-dialog", _params, socket) do
    socket
    |> assign(:show_create_dialog, true)
    |> noreply()
  end

  @impl true
  def handle_event("suggest_assets", _params, socket) do
    scope = socket.assigns.scope

    socket
    |> AiSuggestions.request(scope, fn -> AI.suggest_assets(scope) end)
    |> noreply()
  end

  @impl true
  def handle_event("apply_selection", params, socket) do
    scope = %Scope{} = socket.assigns.scope

    new_assets =
      socket
      |> AiSuggestions.selected(params)
      |> Enum.map(fn s -> create_asset(scope, s) end)

    socket
    |> assign(:show_suggest_dialog, false)
    |> assign(:assets, socket.assigns.assets ++ new_assets)
    |> noreply()
  end

  @impl true
  def handle_async(:ai_suggestions, result, socket) do
    socket
    |> AiSuggestions.handle_result(result)
    |> noreply()
  end

  # internal

  defp load_and_filter_assets(socket, %{assets: assets}) when is_list(assets) do
    Logger.debug("Assets already provided by caller")
    socket
  end

  defp load_and_filter_assets(socket, %{scope: %Scope{user: user, organisation: org} = scope}) do
    assets =
      case scope do
        %Scope{component: %Component{} = component} ->
          Assets.list_for_component(user, component)

        _ ->
          Assets.list_assets(user, org)
      end

    socket
    |> assign(assets: assets)
  end

  # for example "Protection need: Confidentiality 5, Integrity -, Availability 3"
  defp protection_title(%Asset{} = asset) do
    values =
      Enum.map_join(AssetForm.protection_labels(), ", ", fn {field, label} ->
        "#{label} #{Map.get(asset, field) || "-"}"
      end)

    dgettext("assets", "Protection need") <> ": " <> values
  end

  defp components_of_organisation(%Organisation{} = organisation) do
    Organisation.list_component_options(organisation)
  end

  defp prepare_asset(%{component: %Component{} = component}) do
    Assets.prepare_asset(component)
  end

  defp prepare_asset(_other), do: Assets.prepare_asset()

  defp create_asset(scope, %{name: name, description: desc}) do
    {:ok, asset} = Assets.add_asset_with_name_and_description(scope, name, desc)
    reload(scope, asset)
  end

  # with the associations, and on the page of a component with the origins
  defp reload(%Scope{user: user, component: %Component{} = component}, asset) do
    Enum.find(Assets.list_for_component(user, component), &(&1.id == asset.id)) ||
      Assets.get_asset!(user, asset.id)
  end

  defp reload(%Scope{user: user}, asset), do: Assets.get_asset!(user, asset.id)
end
