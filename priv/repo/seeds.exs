# Script for populating the database. You can run it as:
#
#     mix run priv/repo/seeds.exs
#
# Inside the script, you can read and write to any of your
# repositories directly:
#
#     ThreatShield.Repo.insert!(%ThreatShield.SomeSchema{})
#
# We recommend using the bang functions (`insert!`, `update!`
# and so on) as they will fail if something goes wrong.

# Demo data, if DEMO_PASSWORD is set
if password = System.get_env("DEMO_PASSWORD") do
  {:ok, _} = ThreatShield.DemoData.create(password)
end
