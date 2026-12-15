defmodule ThreatShieldWeb.RiskLive.RiskBoard do
  use ThreatShieldWeb, :live_view

  alias ThreatShield.{Risks, Threats, Mitigations, Members}
  alias ThreatShield.Owner
  alias ThreatShield.Review
  alias ThreatShield.Risks.{Risk, RiskScale}

  import ThreatShield.Analytics.RiskAnalytics
  import ThreatShieldWeb.Helpers
  use Gettext, backend: ThreatShieldWeb.Gettext
  import ThreatShieldWeb.Icons
  import ThreatShieldWeb.Labels, only: [risk_status_label: 1]

  @moduledoc """
  See an overview of all risks in the organisation.
  """

  @impl true
  def render(assigns) do
    ~H"""
    <section class="w-full bg-white py-4 shadow-primary-200 shadow-sm">
      <div class="ts-container">
        <.header>
          <.h1>{dgettext("risks", "Risk board")}</.h1>
          <.h3>
            <span class="text-gray-700 inline-block">
              <Icons.organisation_icon class="w-5 h-5" />
            </span>
            {@organisation.name}
          </.h3>
        </.header>
      </div>
    </section>

    <section class="mx-2 lg:mx-auto lg:px-4 mt-4 flex flex-wrap gap-4 justify-center ">
      <div class="px-6 py-6 bg-white rounded-lg shadow">
        <.risk_matrix
          id="risk_matrix_current"
          title={dgettext("risks", "Current risks")}
          cells={matrix(@risks)}
          scale={@scale}
          unrated={count_unrated(@risks)}
          link={&link_to(&1, @organisation)}
        />
      </div>
      <div class="px-6 py-6 bg-white rounded-lg shadow">
        <.risk_matrix
          id="risk_matrix_target"
          title={dgettext("risks", "Target risks after the treatment")}
          cells={matrix(@risks, :target)}
          scale={@scale}
          unrated={count_unrated(@risks, :target)}
          link={&link_to(&1, @organisation)}
        />
        <p class="mt-4 px-2 text-sm">
          <.link navigate={~p"/organisations/#{@organisation.id}/risk-scale"} class="underline">
            {dgettext("risks", "Risk scale")}
          </.link>
        </p>
      </div>

      <div class="px-4 pt-4 bg-white rounded-lg shadow" id="risks_by_status" phx-update="ignore">
        <h2 class="px-2 font-semibold flex">
          <.risk_icon class="w-5 h-6 mr-2" />{dgettext("risks", "Risk by status")}
        </h2>
        <div
          class="chart px-2 lg:px-4 w-[16rem] lg:w-[22rem] xl:w-[22rem] "
          data-chart-type="doughnut"
          data-data-point-label={dgettext("risk-board", "Number of risks")}
          data-datasets={@risks_by_status.data |> Jason.encode!()}
          data-dataset-labels={@risks_by_status.labels |> Jason.encode!()}
          data-colors={@risks_by_status.colors |> Jason.encode!()}
        >
          <canvas></canvas>
        </div>
        <h2 class="px-2 font-semibold flex">
          <.mitigation_icon class="w-6 h-6 mr-2" />{dgettext("risks", "Mitigations by status")}
        </h2>
        <div
          class="chart px-2 lg:px-4 py-2 w-[16rem] lg:w-[22rem]"
          data-chart-type="doughnut"
          data-data-point-label={dgettext("risk-board", "Number of mitigations")}
          data-datasets={@mitigations_by_status.data |> Jason.encode!()}
          data-dataset-labels={@mitigations_by_status.labels |> Jason.encode!()}
          data-colors={@mitigations_by_status.colors |> Jason.encode!()}
        >
          <canvas></canvas>
        </div>
      </div>

      <div class="px-6 py-6 bg-white rounded-lg shadow">
        <h2 class="px-2 font-semibold">{dgettext("risks", "Risk summary")}</h2>

        <table class="mt-2 w-full">
          <tr :for={item <- @summary}>
            <td class="pl-2 leading-1">{item.label}</td>
            <td class="pl-8 py-1 text-right">
              {item.value}
            </td>
          </tr>
        </table>
      </div>

      <div class="px-6 py-6 bg-white rounded-lg shadow">
        <h2 class="px-2 font-semibold">{dgettext("risks", "Top 10 risks by score")}</h2>
        <table class="mt-2 w-full">
          <tr
            :for={risk <- top_by_score(@risks)}
            phx-click="risk-selected"
            phx-value-risk-id={risk.id}
            class="cursor-pointer hover:bg-gray-100"
          >
            <td class="pl-2 leading-1">{risk.name}</td>
            <td class="pl-8 py-1">
              <.risk_level_badge risk={risk} scale={@scale} />
            </td>
          </tr>
        </table>
      </div>

      <div class="px-6 py-6 bg-white rounded-lg shadow">
        <h2 class="px-2 font-semibold">{dgettext("risks", "Top 10 risks by costs")}</h2>
        <table class="mt-2 w-full">
          <tr
            :for={risk <- top_by_cost(@risks)}
            phx-click="risk-selected"
            phx-value-risk-id={risk.id}
            class="cursor-pointer hover:bg-gray-100"
          >
            <td class="pl-2 leading-1">{risk.name}</td>
            <td class="px-4 py-2 text-end">
              {risk |> Risk.cost_per_year() |> format_monetary_amount()}
            </td>
          </tr>
        </table>
      </div>
    </section>
    """
  end

  @impl true
  def mount(%{"org_id" => org_id}, _session, socket) do
    user = socket.assigns.current_user
    organisation = Members.get_organisation!(user, org_id)

    risks = Risks.get_all_risks(user, organisation.id)
    mitigations = Mitigations.get_all_mitigations(user, organisation.id)

    socket
    |> assign(:organisation, organisation)
    |> assign(:scale, RiskScale.of(organisation))
    |> assign(:risks, risks)
    |> assign(:risks_by_status, risks_by_status(risks))
    |> assign(:mitigations_by_status, mitigations_by_status(mitigations))
    |> assign(:summary, summary(organisation, risks))
    |> ok()
  end

  @impl true
  def handle_event("risk-selected", %{"risk-id" => risk_id}, socket) do
    {risk_id, _} = Integer.parse(risk_id)

    %Risk{} =
      risk =
      socket.assigns.risks
      |> Enum.find(&(&1.id == risk_id))

    socket
    |> push_navigate(to: link_to(risk, socket.assigns.organisation))
    |> noreply()
  end

  # internal

  defp risks_by_status(risks) do
    groups = Map.new(Risk.statuses(), &{&1, 0})

    groups =
      risks
      |> Enum.reduce(groups, fn risk, acc ->
        Map.update(acc, risk.status, 1, &(&1 + 1))
      end)

    %{
      labels: Enum.map(Risk.statuses(), &risk_status_label/1),
      data: Enum.map(Risk.statuses(), &groups[&1]),
      colors: ["#E23D47", "#E89E2E", "#CA8A04", "#59CE56"]
    }
  end

  defp mitigations_by_status(mitigations) do
    groups = %{
      open: 0,
      in_progress: 0,
      implemented: 0,
      verified: 0,
      failed: 0,
      deferred: 0,
      obsolete: 0
    }

    groups =
      mitigations
      |> Enum.reduce(groups, fn m, acc ->
        Map.update(acc, m.status, 1, &(&1 + 1))
      end)

    %{
      labels: [
        dgettext("mitigations", "State:open"),
        dgettext("mitigations", "State:in_progress"),
        dgettext("mitigations", "State:implemented"),
        dgettext("mitigations", "State:verified"),
        dgettext("mitigations", "State:failed"),
        dgettext("mitigations", "State:deferred"),
        dgettext("mitigations", "State:obsolete")
      ],
      data: [
        groups[:open],
        groups[:in_progress],
        groups[:implemented],
        groups[:verified],
        groups[:failed],
        groups[:deferred],
        groups[:obsolete]
      ],
      colors: ["#E89E2E", "#CCCC10", "#59CE56", "#47A545", "#B53139", "#6997EA", "#6997EA"]
    }
  end

  defp summary(organisation, risks) do
    today = Date.utc_today()
    open = Risk.statuses() -- [:closed]

    [
      %{
        label: dgettext("common", "Number of threats"),
        value: Threats.count_all_threats(organisation)
      },
      %{label: dgettext("common", "Number of risks"), value: Enum.count(risks)},
      %{
        label: dgettext("risks", "High risks"),
        value: Enum.count(risks, &(Risk.level(&1, RiskScale.of(organisation)) == :high))
      },
      %{
        label: dgettext("risks", "Risks without owner"),
        value: Enum.count(risks, &is_nil(Owner.label(&1)))
      },
      %{
        label: dgettext("risks", "Overdue reviews"),
        value: Enum.count(risks, &Review.due?(&1, today))
      },
      %{
        label: dgettext("common", "Number of mitigations"),
        value: Mitigations.count_all_mitigations(organisation)
      },
      %{
        label: dgettext("risks", "Expected costs per year of open risks"),
        value: format_monetary_amount(sum_costs(risks, open))
      },
      %{
        label: dgettext("risks", "Expected costs per year of all risks"),
        value: format_monetary_amount(sum_costs(risks))
      }
    ]
  end
end
