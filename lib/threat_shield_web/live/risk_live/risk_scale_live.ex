defmodule ThreatShieldWeb.RiskLive.RiskScaleLive do
  @moduledoc """
  Shows the risk scale of an organisation. Owners of the organisation can change it, see
  `ThreatShield.Risks.RiskScale`.
  """
  use ThreatShieldWeb, :live_view

  alias ThreatShield.{Members, Organisations}
  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Risks.RiskScale

  @impl true
  def render(assigns) do
    ~H"""
    <section class="w-full bg-white py-4 shadow-primary-200 shadow-xs">
      <div class="ts-container">
        <.header>
          <.h1>{dgettext("risks", "Risk scale")}</.h1>
          <.h3>
            <.link navigate={~p"/organisations/#{@organisation.id}/risk-board"} class="underline">
              {@organisation.name}: {dgettext("risks", "Risk board")}
            </.link>
          </.h3>
        </.header>
      </div>
    </section>

    <section class="ts-container mt-4 px-6 py-6 bg-white rounded-lg shadow-sm">
      <p class="mb-4">
        {dgettext(
          "risks",
          "Risks are rated with a likelihood and an impact from 1 to 5. The score is likelihood × impact, from 1 to 25. The limits below give the risk level of a score."
        )}
      </p>

      <div :if={!@editable} id="risk-scale">
        <p>
          {dgettext("risks", "low")}: 1 – {@scale.medium_from - 1}, {dgettext("risks", "medium")}: {@scale.medium_from} – {@scale.high_from -
            1}, {dgettext("risks", "high")}: {@scale.high_from} – 25
        </p>
        <p class="mt-2">
          {dgettext("risks", "Risks can be accepted up to the level")}: {RiskScale.risk_level_label(
            @scale.accept_up_to
          )}
        </p>
        <div :for={{axis, title} <- axes()} class="mt-4">
          <h2 class="font-semibold">{title}</h2>
          <table class="mt-2">
            <tr :for={{level, number} <- Enum.with_index(Map.fetch!(@scale, axis), 1)}>
              <td class="pr-4 align-top">{number}</td>
              <td class="pr-4 align-top font-medium">{level.name}</td>
              <td class="text-gray-600">{level.description}</td>
            </tr>
          </table>
        </div>
      </div>

      <.simple_form
        :if={@editable}
        for={@form}
        id="risk-scale-form"
        phx-change="validate"
        phx-submit="save"
      >
        <.inputs_for :let={scale} field={@form[:risk_scale]}>
          <div class="lg:grid grid-cols-2 gap-4">
            <.input
              field={scale[:medium_from]}
              type="number"
              min="2"
              max="25"
              label={dgettext("risks", "Medium from score")}
            />
            <.input
              field={scale[:high_from]}
              type="number"
              min="2"
              max="25"
              label={dgettext("risks", "High from score")}
            />
            <.input
              field={scale[:accept_up_to]}
              type="select"
              options={
                for level <- RiskScale.risk_levels(), do: {RiskScale.risk_level_label(level), level}
              }
              label={dgettext("risks", "Risks can be accepted up to the level")}
            />
          </div>
          <div :for={{axis, title} <- axes()}>
            <h2 class="mt-4 font-semibold">{title}</h2>
            <.inputs_for :let={level} field={scale[axis]}>
              <div class="lg:grid grid-cols-3 gap-4">
                <.input field={level[:name]} label={"#{level.index + 1}"} />
                <div class="col-span-2">
                  <.input field={level[:description]} label={dgettext("risks", "Description")} />
                </div>
              </div>
            </.inputs_for>
          </div>
        </.inputs_for>
        <:actions>
          <.button_primary phx-disable-with={dgettext("common", "Saving...")}>
            {dgettext("risks", "Save risk scale")}
          </.button_primary>
        </:actions>
      </.simple_form>
    </section>
    """
  end

  @impl true
  def mount(%{"org_id" => org_id}, _session, socket) do
    user = socket.assigns.current_user
    %Organisation{} = organisation = Members.get_organisation!(user, org_id)
    membership = Enum.find(organisation.memberships, &(&1.user_id == user.id))

    socket
    |> assign(:page_title, dgettext("risks", "Risk scale"))
    |> assign(:editable, may?(membership, :edit_risk_scale))
    |> assign_organisation(organisation)
    |> ok()
  end

  @impl true
  def handle_event("validate", %{"organisation" => params}, socket) do
    changeset =
      socket.assigns.organisation
      |> Organisations.change_risk_scale(params)
      |> Map.put(:action, :validate)

    socket |> assign(:form, to_form(changeset)) |> noreply()
  end

  def handle_event("save", %{"organisation" => params}, socket) do
    user = socket.assigns.current_user

    case Organisations.update_risk_scale(user, socket.assigns.organisation.id, params) do
      {:ok, organisation} ->
        socket
        |> put_flash(:info, dgettext("risks", "The risk scale is saved."))
        |> assign_organisation(organisation)
        |> noreply()

      {:error, %Ecto.Changeset{} = changeset} ->
        socket |> assign(:form, to_form(changeset)) |> noreply()
    end
  end

  defp assign_organisation(socket, %Organisation{} = organisation) do
    socket
    |> assign(:organisation, organisation)
    |> assign(:scale, RiskScale.of(organisation))
    |> assign(:form, to_form(Organisations.change_risk_scale(organisation)))
  end

  defp axes() do
    [likelihood: dgettext("risks", "Likelihood"), impact: dgettext("risks", "Impact")]
  end
end
