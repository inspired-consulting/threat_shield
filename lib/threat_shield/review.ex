defmodule ThreatShield.Review do
  @moduledoc """
  The reviews of assets and risks: the fields `last_review` and `next_review`.
  """

  @doc """
  True if the date of the next review is before `today`.
  """
  def due?(%{next_review: %Date{} = next}, %Date{} = today), do: Date.before?(next, today)
  def due?(_entity, _today), do: false
end
