defmodule ThreatShield.ComponentsFixtures do
  @moduledoc """
  This module defines test helpers for creating
  entities via the `ThreatShield.Components` context.
  """

  @doc """
  Generate a component.
  """
  def component_fixture(user, organisation, attrs \\ %{}) do
    {:ok, component} =
      attrs
      |> Enum.into(%{
        attributes: %{},
        name: "some name",
        description: "some description"
      })
      |> ThreatShield.Components.create_component(user, organisation)

    component
  end
end
