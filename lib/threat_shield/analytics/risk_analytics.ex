defmodule ThreatShield.Analytics.RiskAnalytics do
  @moduledoc """
  Figures of a list of risks for the risk board.
  """

  alias ThreatShield.Risks.Risk

  @doc """
  The sum of the expected costs per year, of all risks or of the risks with one of the statuses.
  """
  def sum_costs(risks),
    do: risks |> Enum.map(&Risk.cost_per_year/1) |> Enum.reject(&is_nil/1) |> Enum.sum()

  def sum_costs(risks, statuses) when is_list(statuses),
    do: risks |> Enum.filter(&(&1.status in statuses)) |> sum_costs()

  @doc """
  The rated risks with the highest current score first.
  """
  def top_by_score(risks, count \\ 10) do
    risks
    |> Enum.filter(&Risk.score/1)
    |> Enum.sort_by(&{-Risk.score(&1), &1.name})
    |> Enum.take(count)
  end

  @doc """
  The risks with a cost estimate, the highest expected cost per year first.
  """
  def top_by_cost(risks, count \\ 10) do
    risks
    |> Enum.filter(&Risk.cost_per_year/1)
    |> Enum.sort_by(&{-Risk.cost_per_year(&1), &1.name})
    |> Enum.take(count)
  end

  @doc """
  The rated risks by the cell of the matrix: `%{{likelihood, impact} => risks}`. With
  `:target`, by the target rating.
  """
  def matrix(risks, rating \\ :current) do
    risks
    |> Enum.map(&{rating(&1, rating), &1})
    |> Enum.filter(fn {{likelihood, impact}, _risk} -> likelihood && impact end)
    |> Enum.group_by(fn {cell, _risk} -> cell end, fn {_cell, risk} -> risk end)
  end

  @doc """
  The number of risks without a complete rating.
  """
  def count_unrated(risks, rating \\ :current) do
    Enum.count(risks, fn risk ->
      {likelihood, impact} = rating(risk, rating)
      is_nil(likelihood) or is_nil(impact)
    end)
  end

  defp rating(%Risk{} = risk, :current), do: {risk.likelihood, risk.impact}
  defp rating(%Risk{} = risk, :target), do: {risk.target_likelihood, risk.target_impact}
end
