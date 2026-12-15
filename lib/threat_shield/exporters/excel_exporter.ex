defmodule ThreatShield.Exporters.ExcelExporter do
  alias ThreatShield.Mitigations.Mitigation
  alias Elixlsx.Workbook
  alias Elixlsx.Sheet

  alias ThreatShield.Threats.Threat
  alias ThreatShield.Components.Component
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Risks.Risk
  alias ThreatShield.Mitigations.Mitigation

  def export(components, threats, assets, risks, mitigations) do
    sheets = [
      sheet_with_components(components),
      sheet_with_threats(threats),
      sheet_with_assets(assets),
      sheet_with_risks(risks),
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
      [title: "Component", width: 25, content: &component_name/1],
      [title: "Asset", width: 25, content: &asset_name/1],
      [title: "Description", width: 200, content: & &1.description]
    ]

    sheet(columns, threats, "Threats")
  end

  def sheet_with_assets(assets) do
    colums = [
      [title: "Key", width: 15, content: & &1.key],
      [title: "Name", width: 50, content: & &1.name],
      [title: "Component", width: 25, content: &component_name/1],
      [title: "Criticality Loss", width: 25, content: & &1.criticality_loss],
      [title: "Criticality Theft", width: 25, content: & &1.criticality_theft],
      [title: "Criticality Publication", width: 25, content: & &1.criticality_publication],
      [title: "Criticality Overall", width: 25, content: & &1.criticality_overall],
      [title: "Description", width: 200, content: & &1.description]
    ]

    sheet(colums, assets, "Assets")
  end

  def sheet_with_risks(risks) do
    colums = [
      [title: "Key", width: 15, content: & &1.key],
      [title: "Name", width: 50, content: & &1.name],
      [title: "Threat", width: 25, content: &threat_name/1],
      [title: "Severity", width: 25, content: & &1.severity],
      [title: "Probability", width: 25, content: & &1.probability],
      [title: "Estimated_cost_per_incidence", width: 25, content: & &1.estimated_cost],
      [title: "Estimated_cost_per_year", width: 25, content: &Risk.estimated_risk_cost/1],
      [title: "Description", width: 200, content: & &1.description]
    ]

    sheet(colums, risks, "Risks")
  end

  def sheet_with_mitigations(mitigations) do
    columns = [
      [title: "Key", width: 15, content: & &1.key],
      [title: "Name", width: 50, content: & &1.name],
      [title: "Risk", width: 50, content: &risk_name/1],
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

  def component_name(%Threat{} = threat), do: component_name(threat.component)

  def component_name(%Component{} = component), do: component.name

  def component_name(_), do: nil

  def asset_name(%Threat{} = threat), do: asset_name(threat.asset)

  def asset_name(%Asset{} = asset), do: asset.name

  def asset_name(_), do: nil

  def threat_name(%Risk{} = risk), do: threat_name(risk.threat)

  def threat_name(%Threat{} = threat), do: threat.name

  def threat_name(_), do: nil

  def risk_name(%Mitigation{} = mitigaton), do: risk_name(mitigaton.risk)

  def risk_name(%Risk{} = risk), do: risk.name

  def risk_name(_), do: nil

  # utilities

  defp header(column) when is_list(column) do
    title = column[:title] || "No title"
    witdh = column[:font_size] || 12
    header(title, witdh)
  end

  defp header(label, size \\ 12) when is_binary(label) do
    [label, bold: true, size: size]
  end
end
