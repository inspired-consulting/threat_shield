defmodule ThreatShield.MailerTest do
  use ExUnit.Case, async: true

  # Production sends mails with Mailgun, all other environments use a different adapter.
  # If a dependency of the adapter is missing, the release starts, but cannot send mails.
  test "the dependencies of the production mail adapter are installed" do
    assert Swoosh.Adapters.Mailgun.validate_dependency() == :ok
  end
end
