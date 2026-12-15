defmodule ThreatShieldWeb.RiskLive.RiskDetails do
  use ThreatShieldWeb, :live_view

  alias ThreatShield.Threats.Threat
  alias ThreatShield.Risks
  alias ThreatShield.Owner
  alias ThreatShield.Review
  alias ThreatShield.Risks.{Risk, RiskScale}
  alias ThreatShield.Mitigations.Mitigation
  import ThreatShieldWeb.ScopeUrlBinding

  import ThreatShieldWeb.Helpers
  import ThreatShieldWeb.Labels

  @moduledoc """
  Live view for showing a risk.
  The risk always belongs to a threat. It applies to the components and assets of the threat.
  """

  @impl true
  def mount(_params, _session, socket) do
    socket
    |> ok()
  end

  @impl true
  def handle_params(%{"risk_id" => risk_id} = params, url, socket) do
    user = socket.assigns.current_user
    risk = %Risk{} = Risks.get_risk!(user, risk_id)
    threat = %Threat{} = risk.threat
    organisation = threat.organisation

    scope = threat_scope(user, threat)

    socket
    |> assign(risk: risk)
    |> assign(threat: threat)
    |> assign(organisation: organisation)
    |> assign(scale: RiskScale.of(organisation))
    |> assign(membership: scope.membership)
    |> assign(scope: scope)
    |> assign(origin: risk_scope_to_url(scope, risk))
    |> add_breadcrumbs(url)
    |> apply_action(socket.assigns.live_action, params)
    |> noreply()
  end

  # A rating as a badge and a text, for example "12 (high): likelihood 3 Possible, impact 4 Major"
  attr :risk, :any, required: true
  attr :scale, :any, required: true
  attr :target, :boolean, required: true

  defp rating_text(assigns) do
    %{risk: risk, scale: scale, target: target} = assigns

    {likelihood, impact} =
      if target,
        do: {risk.target_likelihood, risk.target_impact},
        else: {risk.likelihood, risk.impact}

    text =
      [
        likelihood &&
          dgettext("risks", "likelihood") <>
            " #{likelihood} " <> RiskScale.level(scale, :likelihood, likelihood).name,
        impact &&
          dgettext("risks", "impact") <>
            " #{impact} " <> RiskScale.level(scale, :impact, impact).name
      ]
      |> Enum.filter(&is_binary/1)
      |> Enum.join(", ")

    score = RiskScale.score(likelihood, impact)

    assigns =
      assign(assigns,
        text: text,
        level: RiskScale.risk_level_label(RiskScale.risk_level(scale, score))
      )

    ~H"""
    <p class="flex items-center gap-2">
      <.risk_level_badge
        risk={@risk}
        scale={@scale}
        target={@target}
        size_classes="w-8 h-8 leading-7"
      />
      <span>{@level}<span :if={@text != ""}>: {@text}</span></span>
    </p>
    """
  end

  defp apply_action(socket, :edit_risk, _params) do
    socket
    |> assign(:page_title, "Edit Risk")
  end

  defp apply_action(socket, :show, _params) do
    socket
  end

  defp apply_action(socket, :new_mitigation, _params) do
    socket
    |> assign(:page_title, "New Mitigation")
    |> assign(:mitigation, %Mitigation{})
  end

  # events and notifications

  @impl true
  def handle_event("delete", %{"risk_id" => id}, socket) do
    current_user = socket.assigns.current_user
    threat = socket.assigns.threat

    {1, [_risk | _]} = Risks.delete_risk_by_id!(current_user, id)

    socket
    |> push_navigate(to: get_path_prefix(socket.assigns) <> "/threats/#{threat.id}")
    |> noreply()
  end

  @impl true
  def handle_info({ThreatShieldWeb.RiskLive.RiskForm, {:saved, risk}}, socket) do
    user = socket.assigns.current_user
    risk = Risks.get_risk!(user, risk.id)

    socket
    |> assign(risk: risk)
    |> assign(threat: risk.threat)
    |> assign(organisation: risk.threat.organisation)
    |> assign(:page_title, page_title(socket.assigns.live_action))
    |> noreply()
  end

  @impl true
  def handle_info({ThreatShieldWeb.MitigationLive.MitigationForm, {:saved, _mitigation}}, socket) do
    socket
    |> noreply()
  end

  defp page_title(:show), do: "Show Risk"
  defp page_title(:edit_risk), do: "Edit Risk"
  defp page_title(:new_mitigation), do: "New Mitigation"
end
