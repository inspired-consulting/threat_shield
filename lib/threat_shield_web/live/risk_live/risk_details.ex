defmodule ThreatShieldWeb.RiskLive.RiskDetails do
  use ThreatShieldWeb, :live_view

  alias ThreatShield.Threats.Threat
  alias ThreatShield.Risks
  alias ThreatShield.Owner
  alias ThreatShield.Review
  alias ThreatShield.Risks.{Risk, RiskScale}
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
    |> assign_new(:accept_form, fn -> nil end)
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

  # events and notifications

  @impl true
  def handle_event("open-accept", _params, socket) do
    form = socket.assigns.risk |> Ecto.Changeset.change() |> to_form(as: "acceptance")
    socket |> assign(accept_form: form) |> noreply()
  end

  def handle_event("close-accept", _params, socket) do
    socket |> assign(accept_form: nil) |> noreply()
  end

  def handle_event("accept", %{"acceptance" => params}, socket) do
    %{current_user: user, risk: risk} = socket.assigns

    case Risks.accept_risk(user, risk, params) do
      {:ok, _risk} ->
        socket
        |> assign(accept_form: nil)
        |> reload_risk()
        |> put_flash(:info, dgettext("risks", "The risk is accepted."))
        |> noreply()

      {:error, %Ecto.Changeset{} = changeset} ->
        form = changeset |> Map.put(:action, :validate) |> to_form(as: "acceptance")
        socket |> assign(accept_form: form) |> noreply()
    end
  end

  def handle_event("withdraw-acceptance", _params, socket) do
    %{current_user: user, risk: risk} = socket.assigns
    {:ok, _risk} = Risks.withdraw_acceptance(user, risk)

    socket
    |> reload_risk()
    |> put_flash(:info, dgettext("risks", "The acceptance is withdrawn. The risk is open again."))
    |> noreply()
  end

  def handle_event("delete", %{"risk_id" => id}, socket) do
    current_user = socket.assigns.current_user
    threat = socket.assigns.threat

    {1, [_risk | _]} = Risks.delete_risk_by_id!(current_user, id)

    socket
    |> push_navigate(to: get_path_prefix(socket.assigns) <> "/threats/#{threat.id}")
    |> noreply()
  end

  @impl true
  def handle_info({ThreatShieldWeb.RiskLive.RiskForm, {:saved, _risk}}, socket) do
    socket
    |> reload_risk()
    |> assign(:page_title, page_title(socket.assigns.live_action))
    |> noreply()
  end

  def handle_info({ThreatShieldWeb.MitigationLive.MitigationForm, {:saved, _mitigation}}, socket) do
    socket
    |> noreply()
  end

  defp reload_risk(socket) do
    risk = Risks.get_risk!(socket.assigns.current_user, socket.assigns.risk.id)

    socket
    |> assign(risk: risk)
    |> assign(threat: risk.threat)
    |> assign(organisation: risk.threat.organisation)
  end

  # The acceptance of a risk, or why it cannot be accepted
  attr :risk, :any, required: true
  attr :scale, :any, required: true
  attr :may_accept, :boolean, required: true

  defp acceptance(assigns) do
    %{risk: risk, scale: scale} = assigns
    level = Risk.level(risk, scale)

    assigns =
      assign(assigns,
        state: Risk.acceptance(risk, Date.utc_today()),
        level: level,
        acceptable: RiskScale.acceptable?(scale, level)
      )

    ~H"""
    <div :if={@state == :active} id="acceptance">
      <p>
        {dgettext("risks", "Accepted by %{name} on %{date}, until %{until}",
          name: @risk.accepted_by,
          date: Calendar.strftime(@risk.accepted_at, "%Y-%m-%d"),
          until: @risk.accepted_until
        )}
      </p>
      <p class="whitespace-pre-line text-gray-600">{@risk.acceptance_reason}</p>
      <.button_secondary
        :if={@may_accept}
        type="button"
        phx-click="withdraw-acceptance"
        data-confirm={dgettext("risks", "Withdraw the acceptance and open the risk again?")}
        class="mt-2"
      >
        {dgettext("risks", "Withdraw acceptance")}
      </.button_secondary>
    </div>
    <div :if={@state != :active} id="acceptance">
      <p :if={@state == :expired} class="text-red-700 font-semibold">
        {dgettext("risks", "The acceptance by %{name} expired on %{until}.",
          name: @risk.accepted_by,
          until: @risk.accepted_until
        )}
      </p>
      <p :if={@state == nil} class="text-gray-500">{dgettext("risks", "not accepted")}</p>
      <div :if={@may_accept}>
        <.button_primary :if={@acceptable} type="button" phx-click="open-accept" class="mt-2">
          {dgettext("risks", "Accept risk")}
        </.button_primary>
        <p :if={is_nil(@level)} class="help-text">
          {dgettext("risks", "Rate the risk before it can be accepted.")}
        </p>
        <p :if={@level && !@acceptable} class="help-text">
          {dgettext("risks", "Risks of the level %{level} cannot be accepted, see the risk scale.",
            level: RiskScale.risk_level_label(@level)
          )}
        </p>
      </div>
    </div>
    """
  end

  defp page_title(:show), do: "Show Risk"
  defp page_title(:edit_risk), do: "Edit Risk"
end
