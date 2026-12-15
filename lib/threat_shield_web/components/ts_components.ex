defmodule ThreatShieldWeb.TsComponents do
  @moduledoc """
  Provides custom UI components for ThreatShield.
  """
  use Phoenix.Component

  alias ThreatShield.Scope
  alias ThreatShield.Risks.RiskScale
  alias Phoenix.LiveView.JS

  use ThreatShieldWeb, :verified_routes
  import ThreatShieldWeb.CoreComponents
  import ThreatShieldWeb.Labels
  use Gettext, backend: ThreatShieldWeb.Gettext

  # big building blocks

  slot :name, required: false
  slot :description, required: false
  slot :status, required: false
  slot :attribute, required: false
  slot :custom, required: false
  slot :actions, required: false
  slot :links, required: true
  attr :columns, :integer, default: 2

  def entity_info(assigns) do
    ~H"""
    <section class="w-full bg-white pb-6 shadow-primary-200 shadow-sm">
      <div class="ts-container flex justify-between">
        <div class="min-h-10 pb-2">
          <.h1>
            {render_slot(@name)}
          </.h1>
          <p class="text-sm leading-6 text-gray-600 font-normal">
            {render_slot(@description)}
          </p>
          <div :if={@status != []} class="my-2">
            {render_slot(@status)}
          </div>
        </div>
        <div class="flex gap-2">
          <div :if={@actions != []}>
            {render_slot(@actions)}
          </div>
          <.dropdown>
            <:links>{render_slot(@links)}</:links>
          </.dropdown>
        </div>
      </div>
      <div class="ts-container">
        <%= if @attribute != [] do %>
          <div class={[
            "w-full grid gap-4 mt-0 px-6 py-4 bg-primary-100",
            "grid-cols-#{@columns}"
          ]}>
            {render_slot(@attribute)}
          </div>
        <% end %>
        <%= if @custom != [] do %>
          {render_slot(@custom)}
        <% end %>
      </div>
    </section>
    """
  end

  attr :scope, Scope, required: true
  attr :suggestions, :list, default: []
  attr :listener, :string, required: true
  attr :title, :string, default: "Suggestions"
  attr :loading_title, :string, default: "Asking AI assistant for suggestions"

  def suggestions_dialog(assigns) do
    ~H"""
    <div class="min-h-64 lg:min-w-5xl">
      <div :if={has_suggestions?(assigns)}>
        <.header>
          {@title}
        </.header>

        <.form for={%{}} phx-submit="apply_selection" phx-target={@listener}>
          <.table id="asset_suggestions" rows={@suggestions}>
            <:col :let={suggestion} label={dgettext("common", "Select")}>
              <input type="checkbox" name="selected_suggestions[]" value={suggestion.name} />
            </:col>
            <:col :let={suggestion} label="Name">{suggestion.name}</:col>
            <:col :let={suggestion} label="Description">{suggestion.description}</:col>
          </.table>

          <div>
            <.button_primary phx-disable-with="Saving...">
              {dgettext("common", "Apply selection")}
            </.button_primary>
          </div>
        </.form>
      </div>

      <div :if={not has_suggestions?(assigns)}>
        <.header>
          {@loading_title}
        </.header>

        <ThreatShieldWeb.Spinner.spinner />
      </div>
    </div>
    """
  end

  defp has_suggestions?(assigns) do
    not is_nil(assigns[:suggestions]) and not Enum.empty?(assigns[:suggestions])
  end

  # context menu items

  @doc """
  A context-menu item that deletes the entity of the page. It pushes the event
  "delete" with the given value.
  """
  attr :value, :map, required: true

  def delete_menu_item(assigns) do
    ~H"""
    <li class="context-menu-item">
      <.link phx-click={JS.push("delete", value: @value)} data-confirm="Are you sure?">
        {dgettext("common", "Delete")}
      </.link>
    </li>
    """
  end

  @doc """
  A context-menu item that opens the edit dialog of the entity of the page.
  """
  attr :patch, :string, required: true

  def edit_menu_item(assigns) do
    ~H"""
    <li class="context-menu-item">
      <.link patch={@patch} phx-click={JS.push_focus()}>
        {dgettext("common", "Edit")}
      </.link>
    </li>
    """
  end

  @doc """
  The key of an entity, such as `R-01`, next to its name. Shows nothing without a key.
  """
  attr :entity, :map, required: true

  def entity_key(assigns) do
    ~H"""
    <span
      :if={@entity.key}
      class="mr-1 px-1.5 py-0.5 rounded bg-gray-100 text-gray-600 text-xs font-mono whitespace-nowrap"
    >{@entity.key}</span>
    """
  end

  @doc """
  The form field for the key of an entity. It is locked when the entity has a key.
  """
  attr :field, Phoenix.HTML.FormField, required: true
  attr :entity, :map, required: true
  attr :suggestion, :string, required: true

  def key_input(assigns) do
    ~H"""
    <.input
      field={@field}
      type="text"
      label={dgettext("common", "Key (cannot be changed later)")}
      placeholder={@suggestion}
      disabled={@entity.key != nil}
    />
    """
  end

  @doc """
  A selection of several linked entities, for example the components of a threat. It sends the
  ids as a list, and an empty value, so that no selection removes all links.
  """
  attr :field, Phoenix.HTML.FormField, required: true
  attr :linked, :any, required: true, doc: "the linked entities, if they are loaded"
  attr :label, :string, required: true
  attr :options, :list, required: true

  def link_select(assigns) do
    %{field: field, linked: linked} = assigns

    value =
      case field.form.params[to_string(field.field)] do
        ids when is_list(ids) -> ids
        _ when is_list(linked) -> Enum.map(linked, & &1.id)
        _ -> []
      end

    assigns = assign(assigns, value: value)

    ~H"""
    <div>
      <input type="hidden" name={@field.name <> "[]"} value="" />
      <.input field={@field} type="select" multiple label={@label} options={@options} value={@value} />
    </div>
    """
  end

  @doc """
  The linked entities as links, or a note that there are none.
  """
  attr :entities, :list, required: true

  def entity_links(assigns) do
    ~H"""
    <p :if={@entities == []} class="text-gray-500">{dgettext("common", "not linked")}</p>
    <ul :if={@entities != []}>
      <li :for={entity <- Enum.sort_by(@entities, & &1.name)}>
        <.link navigate={ThreatShieldWeb.Helpers.link_to(entity)} class="underline">
          <.entity_key entity={entity} /> {entity.name}
        </.link>
      </li>
    </ul>
    """
  end

  # simple components

  attr :id, :any, default: nil
  attr :name, :any
  attr :label, :string, default: nil
  attr :value, :any, default: 0.0
  attr :readonly, :boolean, default: false

  attr :field, Phoenix.HTML.FormField,
    doc: "a form field struct retrieved from the form, for example: @form[:email]"

  attr :errors, :list, default: []
  slot :inner_block

  attr :rest, :global,
    include: ~w(accept autocomplete capture cols disabled form list maxlength minlength
                multiple pattern placeholder required rows size step)

  def criticality_picker(assigns) do
    ~H"""
    <.input
      id={@id}
      field={@field}
      type="range"
      label={@label}
      min="0"
      max="5"
      step="0.1"
      readonly={@readonly}
      {@rest}
      style={"background-color: #{color_code_for_criticality(@field.value)}"}
    />
    """
  end

  attr :id, :any, default: nil
  attr :name, :any
  attr :label, :string, default: nil
  attr :value, :any
  attr :title, :string, default: nil

  def criticality_display(assigns) do
    ~H"""
    <div class="flex justify-between">
      <.label for={@id}>{@label}</.label>
      <span
        class="inline-block w-10 h-10 text-center leading-9 text-gray-800 font-semibold rounded-full appearance-none cursor-pointer border-2"
        title={@title}
        style={"background-color: #{color_code_for_criticality(@value, 0.4)}; border-color: #{color_code_for_criticality(@value, 1)}"}
      >
        {@value}
      </span>
    </div>
    """
  end

  attr :value, :any
  attr :title, :string, default: nil
  attr :size_classes, :string, default: "w-10 h-10 leading-9"

  def criticality_badge(assigns) do
    ~H"""
    <span
      class={[
        "inline-block text-center text-gray-900 font-medium rounded-full appearance-none cursor-pointer border-2",
        @size_classes
      ]}
      style={"background-color: #{color_code_for_criticality(@value, 0.4)}; border-color: #{color_code_for_criticality(@value, 1)}"}
      title={@title}
    >
      {@value}
    </span>
    """
  end

  attr :status, :string, default: nil

  def risk_status_badge(assigns) do
    ~H"""
    <span class={[
      "inline-flex items-center rounded-md px-4 py-1 text-xs font-bold text-center leading-1 text-gray-100",
      bg_class_for_risk_status(assigns.status)
    ]}>
      {risk_status_label(assigns.status)}
    </span>
    """
  end

  @doc """
  The score of the current or the target rating of a risk, in the color of its level.
  """
  attr :risk, :any, required: true
  attr :scale, :any, required: true, doc: "the `RiskScale` of the organisation"
  attr :target, :boolean, default: false
  attr :size_classes, :string, default: "w-10 h-10 leading-9"

  def risk_level_badge(assigns) do
    %{risk: risk, scale: scale} = assigns

    {likelihood, impact} =
      if assigns.target,
        do: {risk.target_likelihood, risk.target_impact},
        else: {risk.likelihood, risk.impact}

    score = RiskScale.score(likelihood, impact)
    level = RiskScale.risk_level(scale, score)

    title =
      case score do
        nil ->
          RiskScale.risk_level_label(nil)

        _ ->
          "#{RiskScale.risk_level_label(level)} (#{score}): " <>
            dgettext("risks", "likelihood") <>
            " #{RiskScale.level(scale, :likelihood, likelihood).name}, " <>
            dgettext("risks", "impact") <> " #{RiskScale.level(scale, :impact, impact).name}"
      end

    title = if assigns.target, do: dgettext("risks", "Target") <> ": " <> title, else: title

    assigns = assign(assigns, score: score, level_class: risk_level_class(level), title: title)

    ~H"""
    <span
      class={[
        "inline-block text-center font-semibold rounded-full border-2",
        @size_classes,
        @level_class
      ]}
      title={@title}
    >
      {@score || "-"}
    </span>
    """
  end

  @doc """
  The classes for the color of a risk level.
  """
  def risk_level_class(:high), do: "bg-red-200 border-red-600 text-red-900"
  def risk_level_class(:medium), do: "bg-amber-100 border-amber-500 text-amber-900"
  def risk_level_class(:low), do: "bg-green-100 border-green-600 text-green-900"
  def risk_level_class(_none), do: "bg-gray-100 border-gray-300 text-gray-500"

  @doc """
  The matrix of likelihood and impact, with the risks in their cells. The cells link to the
  risks.
  """
  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :cells, :map, required: true, doc: "from `RiskAnalytics.matrix/2`"
  attr :scale, :any, required: true
  attr :unrated, :integer, default: 0
  attr :link, :any, required: true, doc: "a function that gives the path of a risk"

  def risk_matrix(assigns) do
    ~H"""
    <div id={@id}>
      <h2 class="px-2 font-semibold">{@title}</h2>
      <table class="mt-2 text-xs border-collapse">
        <tr :for={likelihood <- Enum.reverse(RiskScale.levels())}>
          <th
            class="pr-2 text-right font-normal text-gray-600 w-28"
            title={RiskScale.level(@scale, :likelihood, likelihood).description}
          >
            {likelihood} {RiskScale.level(@scale, :likelihood, likelihood).name}
          </th>
          <td
            :for={impact <- RiskScale.levels()}
            class={[
              "border border-white w-24 h-16 align-top p-1",
              risk_level_class(RiskScale.risk_level(@scale, likelihood * impact))
            ]}
          >
            <.link
              :for={risk <- Map.get(@cells, {likelihood, impact}, []) |> Enum.take(3)}
              navigate={@link.(risk)}
              class="block truncate w-24 underline"
              title={risk.name}
            >
              {risk.key || risk.name}
            </.link>
            <span :if={length(Map.get(@cells, {likelihood, impact}, [])) > 3}>
              +{length(Map.get(@cells, {likelihood, impact}, [])) - 3}
            </span>
          </td>
        </tr>
        <tr>
          <th class="text-right pr-2 font-normal text-gray-600">
            {dgettext("risks", "Likelihood")} &uarr; / {dgettext("risks", "Impact")} &rarr;
          </th>
          <th
            :for={impact <- RiskScale.levels()}
            class="font-normal text-gray-600 w-24"
            title={RiskScale.level(@scale, :impact, impact).description}
          >
            {impact} {RiskScale.level(@scale, :impact, impact).name}
          </th>
        </tr>
      </table>
      <p :if={@unrated > 0} class="mt-2 px-2 text-xs text-gray-500">
        {dgettext("risks", "Not rated")}: {@unrated}
      </p>
    </div>
    """
  end

  attr :status, :string, default: nil
  attr :light, :boolean, default: false

  def mitigation_status_badge(assigns) do
    ~H"""
    <span class={[
      "inline-flex items-center rounded-md px-4 py-1 text-xs font-bold text-center leading-1",
      if(@light, do: "bg-neutral-400 text-white", else: "bg-neutral-600 text-gray-100")
    ]}>
      {mitigation_status_label(assigns.status)}
    </span>
    """
  end

  attr :value, :boolean, default: false

  def boolean_status_icon(assigns) do
    ~H"""
    <%= if @value do %>
      <span class="bg-green-200 rounded-full p-1">
        <.icon name="hero-check" class="text-green-600" />
      </span>
    <% else %>
      <span class="bg-red-200 rounded-full p-1">
        <.icon name="hero-x-mark" class="text-red-100 mb-0.5" />
      </span>
    <% end %>
    """
  end

  # utilities

  def color_code_for_criticality(criticality, opacity \\ 1.0)

  def color_code_for_criticality(criticality, opacity) when is_number(criticality) do
    red = if criticality < 2.5, do: trunc(220 * criticality / 2.5), else: 220
    green = if criticality > 2.5, do: trunc(220 * (5 - criticality) / 2.5), else: 220

    blue = 0
    "rgba(#{red}, #{green}, #{blue}, #{opacity})"
  end

  def color_code_for_criticality(criticality, opacity) when is_binary(criticality) do
    case Float.parse(criticality) do
      {criticality, _} -> color_code_for_criticality(criticality, opacity)
      :error -> color_code_for_criticality(0)
    end
  end

  def color_code_for_criticality(_criticality, opacity), do: "rgba(200, 200, 200, #{opacity})"

  def bg_class_for_risk_status(status) do
    case status do
      :identified -> "bg-red-500"
      :assessed -> "bg-orange-600"
      :in_treatment -> "bg-yellow-600"
      :closed -> "bg-green-700"
      _ -> "bg-neutral-600"
    end
  end
end
