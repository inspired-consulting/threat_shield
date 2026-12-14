defmodule ThreatShield.FailingMailAdapter do
  @moduledoc """
  A mail adapter that refuses every mail, like a mail service with an invalid key.

  `use_failing_mail_adapter/0` activates it for one test. It changes the application
  environment, so the test must not run async.
  """
  use Swoosh.Adapter

  import ExUnit.Callbacks, only: [on_exit: 1]

  @impl true
  def deliver(_email, _config), do: {:error, {401, "Forbidden"}}

  def use_failing_mail_adapter do
    config = Application.fetch_env!(:threat_shield, ThreatShield.Mailer)
    Application.put_env(:threat_shield, ThreatShield.Mailer, adapter: __MODULE__)
    on_exit(fn -> Application.put_env(:threat_shield, ThreatShield.Mailer, config) end)
  end
end
