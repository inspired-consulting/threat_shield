defmodule ThreatShield.Exporters.ExcelExporter do
  alias ThreatShield.Mitigations.Mitigation
  alias Elixlsx.Workbook
  alias Elixlsx.Sheet

  alias ThreatShield.Threats.Threat
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Owner
  alias ThreatShield.Components.Component
  alias ThreatShield.Risks.{Risk, RiskScale}
  alias ThreatShield.Mitigations.Mitigation

  def export(components, threats, assets, risks, mitigations, %RiskScale{} = scale) do
    sheets = [
      sheet_with_components(components),
      sheet_with_threats(threats),
      sheet_with_assets(assets),
      sheet_with_risks(risks, scale),
      sheet_with_mitigations(mitigations)
    ]

    %Workbook{sheets: sheets}
    |> Elixlsx.write_to_memory("ThreatModel.xlsx")
    |> case do
      {:ok, {_filename, content}} -> {:ok, content}
      {:error, reason} -> {:error, reason}
    end
  end

  def sheet_with_components(components) do
    part_of = fn component ->
      component |> Component.path(components) |> Enum.map_join(" / ", & &1.name)
    end

    columns = [
      [title: "Key", width: 15, content: & &1.key],
      [title: "Name", width: 50, content: & &1.name],
      [title: "Part of", width: 50, content: part_of],
      [title: "Kind", width: 15, content: &Component.label(&1.kind)],
      [
        title: "Stereotype",
        width: 20,
        content: &(&1.stereotype && Component.label(&1.stereotype))
      ],
      [title: "Description", width: 200, content: & &1.description]
    ]

    # in the order of the tree
    rows = for {component, _depth} <- Component.tree(components, nil), do: component
    sheet(columns, rows, "Components")
  end

  def sheet_with_threats(threats) do
    columns = [
      [title: "Key", width: 15, content: & &1.key],
      [title: "Name", width: 50, content: & &1.name],
      [title: "Components", width: 40, content: &component_names/1],
      [title: "Assets", width: 40, content: &asset_names/1],
      [title: "Description", width: 200, content: & &1.description]
    ]

    sheet(columns, threats, "Threats")
  end

  def sheet_with_assets(assets) do
    colums = [
      [title: "Key", width: 15, content: & &1.key],
      [title: "Name", width: 50, content: & &1.name],
      [title: "Components", width: 40, content: &component_names/1],
      [
        title: "Classification",
        width: 20,
        content: &Asset.classification_label(&1.classification)
      ],
      [title: "Confidentiality", width: 18, content: & &1.confidentiality],
      [title: "Integrity", width: 18, content: & &1.integrity],
      [title: "Availability", width: 18, content: & &1.availability],
      [title: "Protection need", width: 18, content: &Asset.protection_need/1],
      [title: "Owner", width: 30, content: &Owner.label/1],
      [title: "Last review", width: 15, content: &date(&1.last_review)],
      [title: "Next review", width: 15, content: &date(&1.next_review)],
      [title: "Description", width: 200, content: & &1.description]
    ]

    sheet(colums, assets, "Assets")
  end

  def sheet_with_risks(risks, %RiskScale{} = scale) do
    colums = [
      [title: "Key", width: 15, content: & &1.key],
      [title: "Name", width: 50, content: & &1.name],
      [title: "Threat", width: 25, content: &threat_name/1],
      [title: "Status", width: 15, content: &to_string(&1.status)],
      [title: "Treatment", width: 15, content: &Risk.treatment_label(&1.treatment)],
      [title: "Likelihood", width: 12, content: & &1.likelihood],
      [title: "Impact", width: 12, content: & &1.impact],
      [title: "Score", width: 10, content: &Risk.score/1],
      [title: "Level", width: 12, content: &level_name(Risk.level(&1, scale))],
      [title: "Target likelihood", width: 18, content: & &1.target_likelihood],
      [title: "Target impact", width: 15, content: & &1.target_impact],
      [title: "Target score", width: 14, content: &Risk.score(&1, :target)],
      [title: "Target level", width: 14, content: &level_name(Risk.level(&1, scale, :target))],
      [title: "Reason for the rating", width: 50, content: & &1.rating_reason],
      [title: "Accepted by", width: 30, content: & &1.accepted_by],
      [
        title: "Accepted on",
        width: 15,
        content: &date(&1.accepted_at && DateTime.to_date(&1.accepted_at))
      ],
      [title: "Accepted until", width: 15, content: &date(&1.accepted_until)],
      [title: "Reason for the acceptance", width: 50, content: & &1.acceptance_reason],
      [title: "Owner", width: 30, content: &Owner.label/1],
      [title: "Last review", width: 15, content: &date(&1.last_review)],
      [title: "Next review", width: 15, content: &date(&1.next_review)],
      [title: "Cost per event", width: 18, content: & &1.cost_per_event],
      [title: "Events per year", width: 18, content: & &1.events_per_year],
      [title: "Cost per year", width: 18, content: &Risk.cost_per_year/1],
      [title: "Description", width: 200, content: & &1.description]
    ]

    sheet(colums, risks, "Risks")
  end

  def sheet_with_mitigations(mitigations) do
    columns = [
      [title: "Key", width: 15, content: & &1.key],
      [title: "Name", width: 50, content: & &1.name],
      [title: "Risks", width: 50, content: &risk_names/1],
      [title: "Status", width: 15, content: &to_string(&1.status)],
      [title: "Due date", width: 15, content: &date(&1.due_date)],
      [title: "Owner", width: 30, content: &Owner.label/1],
      [title: "Implementation date", width: 20, content: &date(&1.implementation_date)],
      [title: "Verification date", width: 20, content: &date(&1.verification_date)],
      [title: "Description", width: 200, content: & &1.description]
    ]

    sheet(columns, mitigations, "Mitigations")
  end

  # sheet generators

  def sheet(columns, data, name) do
    header_row =
      columns
      |> Enum.map(fn column -> header(column) end)

    rows =
      data
      |> Enum.map(fn row ->
        Enum.map(columns, fn column -> column[:content].(row) end)
      end)

    col_widths =
      columns |> Enum.with_index(fn el, idx -> {idx + 1, el[:width] || 50} end) |> Enum.into(%{})

    %Sheet{
      name: name,
      rows: [header_row] ++ rows,
      col_widths: col_widths
    }
  end

  # labels

  # the names of the linked entities
  def component_names(%{components: components}) when is_list(components), do: names(components)
  def component_names(_entity), do: nil

  def asset_names(%Threat{assets: assets}) when is_list(assets), do: names(assets)
  def asset_names(_entity), do: nil

  defp names([]), do: nil
  defp names(entities), do: entities |> Enum.map(& &1.name) |> Enum.sort() |> Enum.join(", ")

  def threat_name(%Risk{} = risk), do: threat_name(risk.threat)

  def threat_name(%Threat{} = threat), do: threat.name

  def threat_name(_), do: nil

  def risk_names(%Mitigation{risks: risks}) when is_list(risks), do: names(risks)
  def risk_names(_mitigation), do: nil

  # utilities

  defp level_name(nil), do: nil
  defp level_name(level), do: to_string(level)

  defp date(%Date{} = date), do: Date.to_iso8601(date)
  defp date(nil), do: nil

  defp header(column) when is_list(column) do
    title = column[:title] || "No title"
    witdh = column[:font_size] || 12
    header(title, witdh)
  end

  defp header(label, size \\ 12) when is_binary(label) do
    [label, bold: true, size: size]
  end
end
