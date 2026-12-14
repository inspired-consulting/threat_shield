defmodule ThreatShieldWeb.HelpersTest do
  use ExUnit.Case, async: true

  import ThreatShieldWeb.Helpers

  test "formats dates and times" do
    assert convert_date(~N[2026-03-05 07:08:09]) == "05.03.2026"
    assert format_datetime(~N[2026-03-05 07:08:09]) == "2026-03-05 - 07:08:09"
  end

  test "formats numbers without decimals and with dots between thousands" do
    assert format_number(nil) == "-"
    assert format_number(0) == "0"
    assert format_number(999) == "999"
    assert format_number(1000) == "1.000"
    assert format_number(1_234_567) == "1.234.567"
    assert format_number(-1_234_567) == "-1.234.567"
    assert format_number(1234.5) == "1.235"
    assert format_number(0.4) == "0"
  end

  test "formats monetary amounts" do
    assert format_monetary_amount(nil) == "-"
    assert format_monetary_amount(25_000) == "25.000 EUR"
    assert format_monetary_amount(25_000, "USD") == "25.000 USD"
  end
end
