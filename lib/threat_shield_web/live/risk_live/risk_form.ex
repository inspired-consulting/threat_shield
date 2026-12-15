defmodule ThreatShieldWeb.RiskLive.RiskForm do
  use ThreatShieldWeb, :live_component

  import ThreatShieldWeb.FormHelpers

  alias ThreatShield.Owner
  alias ThreatShield.Risks
  alias ThreatShield.Risks.{Risk, RiskScale}
  alias ThreatShieldWeb.Labels

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <.header>
        {@title}
      </.header>
      <p class="help-text">
        {dgettext(
          "risks",
          "Risk: short description"
        )}
      </p>

      <.simple_form
        for={@form}
        id="risk-form"
        phx-target={@myself}
        phx-change="validate"
        phx-submit="save"
      >
        <.key_input field={@form[:key]} entity={@risk} suggestion={@suggested_key} />
        <.input field={@form[:name]} type="text" label="Name" />
        <.input field={@form[:description]} type="textarea" label="Description" />
        <div class="lg:grid grid-cols-2 gap-4">
          <.input
            field={@form[:status]}
            type="select"
            label={dgettext("risks", "Status")}
            options={status_options()}
          />
          <.input
            field={@form[:treatment]}
            type="select"
            label={dgettext("risks", "Treatment")}
            prompt={dgettext("risks", "not decided")}
            options={for t <- Risk.treatments(), do: {Risk.treatment_label(t), t}}
          />
        </div>
        <hr />
        <.label>{dgettext("risks", "Current rating")}</.label>
        <div class="lg:grid grid-cols-2 gap-4">
          <.rating_select form={@form} field={:likelihood} axis={:likelihood} scale={@scale} />
          <.rating_select form={@form} field={:impact} axis={:impact} scale={@scale} />
        </div>
        <.input
          field={@form[:rating_reason]}
          type="textarea"
          label={dgettext("risks", "Reason for the rating")}
        />
        <.label>{dgettext("risks", "Target rating after the treatment")}</.label>
        <div class="lg:grid grid-cols-2 gap-4">
          <.rating_select form={@form} field={:target_likelihood} axis={:likelihood} scale={@scale} />
          <.rating_select form={@form} field={:target_impact} axis={:impact} scale={@scale} />
        </div>
        <hr />
        <div class="lg:grid grid-cols-2 gap-4">
          <.input
            field={@form[:cost_per_event]}
            type="number"
            label={dgettext("risks", "Cost per event in EUR")}
            min="0"
          />
          <.input
            field={@form[:events_per_year]}
            type="number"
            label={dgettext("risks", "Events per year")}
            step="0.01"
            min="0"
          />
        </div>
        <div class="lg:grid grid-cols-2 gap-4">
          <.input
            field={@form[:owner_member_id]}
            type="select"
            label={dgettext("risks", "Owner (member)")}
            prompt={dgettext("risks", "no member")}
            options={@owner_options}
          />
          <.input
            field={@form[:owner_text]}
            type="text"
            label={dgettext("risks", "Owner (role or name)")}
          />
        </div>
        <div class="lg:grid grid-cols-2 gap-4">
          <.input field={@form[:last_review]} type="date" label={dgettext("risks", "Last review")} />
          <.input field={@form[:next_review]} type="date" label={dgettext("risks", "Next review")} />
        </div>
        <:actions>
          <.button_primary phx-disable-with={dgettext("common", "Saving...")}>
            Save Risk
          </.button_primary>
        </:actions>
      </.simple_form>
    </div>
    """
  end

  # A level of the scale, with the description of the selected level below
  attr :form, :any, required: true
  attr :field, :atom, required: true
  attr :axis, :atom, required: true
  attr :scale, :any, required: true

  defp rating_select(assigns) do
    %{form: form, field: field, axis: axis, scale: scale} = assigns

    selected =
      case form[field].value do
        value when is_integer(value) -> RiskScale.level(scale, axis, value)
        value when is_binary(value) -> RiskScale.level(scale, axis, parse(value))
        _ -> nil
      end

    options =
      for number <- RiskScale.levels(),
          do: {"#{number} – #{RiskScale.level(scale, axis, number).name}", number}

    label =
      if axis == :likelihood,
        do: dgettext("risks", "Likelihood"),
        else: dgettext("risks", "Impact")

    assigns = assign(assigns, selected: selected, options: options, label: label)

    ~H"""
    <div>
      <.input
        field={@form[@field]}
        type="select"
        label={@label}
        prompt={dgettext("risks", "not rated")}
        options={@options}
      />
      <p :if={@selected} class="mt-1 text-xs text-gray-500">{@selected.description}</p>
    </div>
    """
  end

  defp parse(value) do
    case Integer.parse(value) do
      {number, ""} -> number
      _ -> nil
    end
  end

  @impl true
  def update(%{risk: risk} = assigns, socket) do
    %{current_user: user, organisation: organisation} = assigns

    socket
    |> assign(assigns)
    |> assign(scale: RiskScale.of(organisation))
    |> assign(owner_options: Owner.options(user, organisation.id))
    |> assign_form_with_key(user, organisation.id, risk, &Risks.change_risk/2)
    |> ok()
  end

  @impl true
  def handle_event("validate", %{"risk" => risk_params}, socket) do
    changeset =
      socket.assigns.risk
      |> Risks.change_risk(risk_params)
      |> Map.put(:action, :validate)

    {:noreply, assign_form(socket, changeset)}
  end

  def handle_event("save", %{"risk" => risk_params}, socket) do
    save_risk(socket, socket.assigns.action, risk_params)
  end

  def status_options() do
    Labels.available_risk_states()
    |> Enum.map(fn {key, label} -> {label, key} end)
  end

  defp save_risk(socket, :edit_risk, risk_params) do
    %{current_user: user, risk: risk} = socket.assigns

    result = Risks.update_risk(user, risk, risk_params)

    socket
    |> handle_save_result(result, __MODULE__, "Risk updated successfully")
    |> noreply()
  end

  defp save_risk(socket, :new_risk, risk_params) do
    %{current_user: user, threat: threat} = socket.assigns

    result = Risks.create_risk(user, threat.id, risk_params)

    socket
    |> handle_save_result(result, __MODULE__, "Risk created successfully")
    |> noreply()
  end
end
