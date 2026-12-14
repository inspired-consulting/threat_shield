defmodule ThreatShieldWeb.MitigationLive.MitigationForm do
  use ThreatShieldWeb, :live_component

  import ThreatShieldWeb.FormHelpers

  alias ThreatShield.Mitigations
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
          type="text"
          label={dgettext("mitigations", "Description")}
        />
        <.input field={@form[:issue_link]} type="text" label={dgettext("mitigations", "Issue link")} />
        <.input
          field={@form[:status]}
          type="select"
          label={dgettext("mitigations", "Status")}
          options={status_options()}
        />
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
    # a new mitigation has no organisation yet, but its risk has one
    organisation_id = mitigation.organisation_id || assigns.risk.organisation_id

    socket
    |> assign(assigns)
    |> assign_form_with_key(
      assigns.current_user,
      organisation_id,
      mitigation,
      &Mitigations.change_mitigation/2
    )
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
    user = socket.assigns.current_user

    result = Mitigations.update_mitigation(user, socket.assigns.mitigation, mitigation_params)

    socket
    |> handle_save_result(result, __MODULE__, "Mitigation updated successfully")
    |> noreply()
  end

  defp save_mitigation(socket, :new_mitigation, mitigation_params) do
    %{current_user: user, risk: risk} = socket.assigns

    result = Mitigations.create_mitigation(user, risk, mitigation_params)

    socket
    |> handle_save_result(result, __MODULE__, "Mitigation created successfully")
    |> noreply()
  end
end
