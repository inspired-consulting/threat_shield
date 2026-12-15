defmodule ThreatShieldWeb.AssetLive.AssetForm do
  use ThreatShieldWeb, :live_component

  import ThreatShieldWeb.FormHelpers

  alias ThreatShield.Scope
  alias ThreatShield.Assets
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Owner

  import ThreatShieldWeb.TsComponents

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <.header>
        {@title}
      </.header>
      <p>
        {dgettext(
          "assets",
          "Asset: long description"
        )}
      </p>

      <.simple_form
        for={@form}
        id="asset-form"
        phx-target={@myself}
        phx-change="validate"
        phx-submit="save"
      >
        <.key_input field={@form[:key]} entity={@asset} suggestion={@suggested_key} />
        <.input field={@form[:name]} type="text" label="Name" required />
        <.input field={@form[:description]} type="textarea" label="Description" required />
        <.link_select
          :if={assigns[:component_options]}
          field={@form[:component_ids]}
          linked={@asset.components}
          label={dgettext("assets", "Components")}
          options={@component_options}
        />
        <hr />
        <div class="lg:grid grid-cols-3 gap-4">
          <.input
            :for={{field, label} <- protection_labels()}
            field={@form[field]}
            type="select"
            label={label}
            prompt={dgettext("assets", "not rated")}
            options={level_options()}
          />
        </div>
        <.input
          field={@form[:classification]}
          type="select"
          label={dgettext("assets", "Classification")}
          prompt={dgettext("assets", "not classified")}
          options={classification_options()}
        />
        <div class="lg:grid grid-cols-2 gap-4">
          <.input
            field={@form[:owner_member_id]}
            type="select"
            label={dgettext("assets", "Owner (member)")}
            prompt={dgettext("assets", "no member")}
            options={@owner_options}
          />
          <.input
            field={@form[:owner_text]}
            type="text"
            label={dgettext("assets", "Owner (role or name)")}
          />
        </div>
        <div class="lg:grid grid-cols-2 gap-4">
          <.input field={@form[:last_review]} type="date" label={dgettext("assets", "Last review")} />
          <.input field={@form[:next_review]} type="date" label={dgettext("assets", "Next review")} />
        </div>
        <:actions>
          <.button_primary phx-disable-with="Saving...">Save Asset</.button_primary>
        </:actions>
      </.simple_form>
    </div>
    """
  end

  @impl true
  def update(%{asset: asset} = assigns, socket) do
    %Scope{user: user, organisation: organisation} = assigns.scope

    socket
    |> assign(assigns)
    |> assign(owner_options: Owner.options(user, organisation.id))
    |> assign_form_with_key(user, organisation.id, asset, &Assets.change_asset/2)
    |> ok()
  end

  @impl true
  def handle_event("validate", %{"asset" => asset_params}, socket) do
    changeset =
      socket.assigns.asset
      |> Assets.change_asset(asset_params)
      |> Map.put(:action, :validate)

    {:noreply, assign_form(socket, changeset)}
  end

  def handle_event("save", %{"asset" => asset_params}, socket) do
    save_asset(socket, socket.assigns.action, asset_params)
  end

  defp save_asset(socket, :edit, asset_params) do
    scope = %Scope{} = socket.assigns.scope

    result = Assets.update_asset(scope.user, socket.assigns.asset, asset_params)

    socket
    |> handle_save_result(result, __MODULE__, "Asset updated successfully")
    |> noreply()
  end

  defp save_asset(socket, :new_asset, asset_params) do
    scope = %Scope{} = socket.assigns.scope

    result = Assets.create_asset(scope.user, scope.organisation, asset_params)
    socket = handle_save_result(socket, result, __MODULE__, "Asset created successfully")

    with {:ok, asset} <- result do
      notify_asset_list(id: socket.assigns.parent_id, added_asset: asset)
    end

    noreply(socket)
  end

  def protection_labels() do
    [
      confidentiality: dgettext("assets", "Confidentiality"),
      integrity: dgettext("assets", "Integrity"),
      availability: dgettext("assets", "Availability")
    ]
  end

  defp level_options(),
    do: for({level, name} <- Asset.levels(), do: {"#{level} – #{name}", level})

  defp classification_options(),
    do: for(c <- Asset.classifications(), do: {Asset.classification_label(c), c})

  defp notify_asset_list(msg),
    do: send_update(self(), ThreatShieldWeb.AssetLive.AssetsList, msg)
end
