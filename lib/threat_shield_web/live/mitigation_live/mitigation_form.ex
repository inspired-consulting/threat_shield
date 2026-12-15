defmodule ThreatShieldWeb.MitigationLive.MitigationForm do
  use ThreatShieldWeb, :live_component

  import ThreatShieldWeb.FormHelpers
  import ThreatShieldWeb.TsComponents

  alias ThreatShield.Mitigations
  alias ThreatShield.Owner
  alias ThreatShield.Risks
  alias ThreatShield.Scope
  alias ThreatShieldWeb.Labels

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <.header>
        {@title}
        <:subtitle>
          {dgettext(
            "mitigations",
            "Mitigations: short description"
          )}
        </:subtitle>
      </.header>

      <.simple_form
        for={@form}
        id="mitigation-form"
        phx-target={@myself}
        phx-change="validate"
        phx-submit="save"
      >
        <.key_input field={@form[:key]} entity={@mitigation} suggestion={@suggested_key} />
        <.input field={@form[:name]} type="text" label={dgettext("mitigations", "Name")} />
        <.input
          field={@form[:description]}
          type="textarea"
          label={dgettext("mitigations", "Description")}
        />
        <.link_select
          field={@form[:risk_ids]}
          linked={@mitigation.risks}
          label={dgettext("mitigations", "Reduces the risks")}
          options={@risk_options}
        />
        <div class="lg:grid grid-cols-2 gap-4">
          <.input
            field={@form[:status]}
            type="select"
            label={dgettext("mitigations", "Status")}
            options={status_options()}
          />
          <.input field={@form[:due_date]} type="date" label={dgettext("mitigations", "Due date")} />
        </div>
        <div class="lg:grid grid-cols-2 gap-4">
          <.input
            field={@form[:owner_member_id]}
            type="select"
            label={dgettext("mitigations", "Owner (member)")}
            prompt={dgettext("mitigations", "no member")}
            options={@owner_options}
          />
          <.input
            field={@form[:owner_text]}
            type="text"
            label={dgettext("mitigations", "Owner (role or name)")}
          />
        </div>
        <.input field={@form[:issue_link]} type="text" label={dgettext("mitigations", "Issue link")} />
        <hr />
        <.input
          field={@form[:implementation_notes]}
          type="text"
          label={dgettext("mitigations", "Implementation notes")}
        />
        <.input
          field={@form[:implementation_date]}
          type="date"
          label={dgettext("mitigations", "Implementation date")}
        />

        <hr />
        <.input
          field={@form[:verification_method]}
          type="text"
          label={dgettext("mitigations", "Verification method")}
        />
        <.input
          field={@form[:verification_result]}
          type="text"
          label={dgettext("mitigations", "Verification result")}
        />
        <.input
          field={@form[:verification_date]}
          type="date"
          label={dgettext("mitigations", "Verification date")}
        />

        <:actions>
          <.button_primary phx-disable-with="Saving...">Save Mitigation</.button_primary>
        </:actions>
      </.simple_form>
    </div>
    """
  end

  @impl true
  def update(%{mitigation: mitigation} = assigns, socket) do
    %Scope{user: user, organisation: organisation} = assigns.scope

    socket
    |> assign(assigns)
    |> assign(risk_options: Risks.list_risk_options(user, organisation.id))
    |> assign(owner_options: Owner.options(user, organisation.id))
    |> assign_form_with_key(user, organisation.id, mitigation, &Mitigations.change_mitigation/2)
    |> ok()
  end

  @impl true
  def handle_event("validate", %{"mitigation" => mitigation_params}, socket) do
    changeset =
      socket.assigns.mitigation
      |> Mitigations.change_mitigation(mitigation_params)
      |> Map.put(:action, :validate)

    {:noreply, assign_form(socket, changeset)}
  end

  def handle_event("save", %{"mitigation" => mitigation_params}, socket) do
    save_mitigation(socket, socket.assigns.action, mitigation_params)
  end

  def status_options() do
    Labels.available_mitigation_states()
    |> Enum.map(fn {key, label} -> {label, key} end)
  end

  defp save_mitigation(socket, :edit_mitigation, mitigation_params) do
    %Scope{user: user} = socket.assigns.scope

    result = Mitigations.update_mitigation(user, socket.assigns.mitigation, mitigation_params)

    socket
    |> handle_save_result(result, __MODULE__, "Mitigation updated successfully")
    |> noreply()
  end

  defp save_mitigation(socket, :new_mitigation, mitigation_params) do
    %Scope{user: user, organisation: organisation} = socket.assigns.scope

    result = Mitigations.create_mitigation(user, organisation, mitigation_params)
    socket = handle_save_result(socket, result, __MODULE__, "Mitigation created successfully")

    with {:ok, mitigation} <- result do
      send_update(self(), ThreatShieldWeb.MitigationLive.MitigationsList,
        id: socket.assigns.parent_id,
        added_mitigation: mitigation
      )
    end

    noreply(socket)
  end
end
