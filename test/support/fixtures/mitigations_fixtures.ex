defmodule ThreatShield.MitigationsFixtures do
  @moduledoc """
  This module defines test helpers for creating
  entities via the `ThreatShield.Mitigations` context.
  """

  @doc """
  Generate a mitigation in the organisation of the risk, linked to the risk.
  """
  def mitigation_fixture(user, risk, attrs \\ %{}) do
    attrs =
      attrs
      |> Enum.into(%{
        name: "some name",
        description: "some description",
        risk_ids: [risk.id]
      })

    organisation = %ThreatShield.Accounts.Organisation{id: risk.organisation_id}
    {:ok, mitigation} = ThreatShield.Mitigations.create_mitigation(user, organisation, attrs)

    mitigation
  end
end
