defmodule ThreatShieldWeb.ExportController do
  use ThreatShieldWeb, :controller

  alias ThreatShield.Organisations
  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Exporters.ExcelExporter
  alias ThreatShield.Risks.RiskScale

  def export_to_excel(conn, %{"org_id" => org_id} = _params) do
    user = conn.assigns.current_user

    org = %Organisation{} = Organisations.get_organisation!(user, org_id)
    risks = ThreatShield.Risks.get_all_risks(user, org_id)
    mitigations = ThreatShield.Mitigations.get_all_mitigations(user, org_id)

    scale = RiskScale.of(org)

    case ExcelExporter.export(org.components, org.threats, org.assets, risks, mitigations, scale) do
      {:ok, content} ->
        send_download(conn, {:binary, content},
          filename: "ThreatModel_#{org.name}.xlsx",
          content_disposition: "attachment",
          content_type: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        )

      {:error, reason} ->
        conn
        |> put_flash(:error, "Error exporting threats: #{inspect(reason)}")
        |> redirect(to: ~p"/organisations/#{org.id}")
    end
  end

  # internal
end
