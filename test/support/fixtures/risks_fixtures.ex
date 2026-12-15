defmodule ThreatShield.RisksFixtures do
  @moduledoc """
  This module defines test helpers for creating
  entities via the `ThreatShield.Risks` context.
  """

  @doc """
  Generate a risk.
  """
  def risk_fixture(user, threat_id, attrs \\ %{}) do
    attrs =
      attrs
      |> Enum.into(%{
        name: "some name",
        description: "some description",
        cost_per_event: 42,
        events_per_year: 120.5
      })

    {:ok, risk} = ThreatShield.Risks.create_risk(user, threat_id, attrs)

    risk
  end
end
