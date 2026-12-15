defmodule ThreatShield.Analytics.RiskAnalyticsTest do
  use ExUnit.Case

  alias ThreatShield.Analytics.RiskAnalytics
  alias ThreatShield.Risks.Risk

  test "can handle empty lists" do
    assert RiskAnalytics.sum_costs([]) == 0
    assert RiskAnalytics.top_by_score([]) == []
    assert RiskAnalytics.top_by_cost([]) == []
    assert RiskAnalytics.matrix([]) == %{}
    assert RiskAnalytics.count_unrated([]) == 0
  end

  test "figures of rated and unrated risks" do
    a = %Risk{name: "a", likelihood: 2, impact: 3, cost_per_event: 100, events_per_year: 0.5}
    b = %Risk{name: "b", likelihood: 4, impact: 4, target_likelihood: 2, target_impact: 3}
    c = %Risk{name: "c", likelihood: 2, impact: 3, status: :closed, cost_per_event: 10}
    d = %Risk{name: "d", impact: 5, cost_per_event: 1_000, events_per_year: 2.0, status: :closed}
    risks = [a, b, c, d]

    assert RiskAnalytics.sum_costs(risks) == 2_050
    assert RiskAnalytics.sum_costs(risks, [:closed]) == 2_000
    assert RiskAnalytics.top_by_score(risks) == [b, a, c]
    assert RiskAnalytics.top_by_cost(risks, 1) == [d]
    assert RiskAnalytics.matrix(risks) == %{{2, 3} => [a, c], {4, 4} => [b]}
    assert RiskAnalytics.matrix(risks, :target) == %{{2, 3} => [b]}
    assert RiskAnalytics.count_unrated(risks) == 1
    assert RiskAnalytics.count_unrated(risks, :target) == 3
  end
end
