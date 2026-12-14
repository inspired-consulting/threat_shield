defmodule ThreatShield.ApiTokensFixtures do
  @moduledoc """
  This module defines test helpers for creating
  entities via the `ThreatShield.ApiTokens` context.
  """

  @doc """
  Creates a token and returns its secret.
  """
  def api_token_fixture(user, organisation, attrs \\ %{}) do
    attrs =
      Enum.into(attrs, %{
        name: "some token",
        organisation_id: organisation.id,
        read_only: false,
        valid_days: 30
      })

    {:ok, _token, secret} = ThreatShield.ApiTokens.create_token(user, attrs)
    secret
  end
end
