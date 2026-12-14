defmodule ThreatShield.Release do
  @moduledoc """
  Used for executing DB release tasks when run in production without Mix
  installed.
  """
  @app :threat_shield

  def migrate do
    load_app()

    for repo <- repos() do
      {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :up, all: true))
    end
  end

  def rollback(repo, version) do
    load_app()
    {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :down, to: version))
  end

  @doc """
  Creates the demo data, if the environment variable `DEMO_PASSWORD` is set.
  """
  def create_demo_data do
    case System.get_env("DEMO_PASSWORD") do
      empty when empty in [nil, ""] ->
        IO.puts("Demo data: skipped, DEMO_PASSWORD is not set")

      password ->
        load_app()

        {:ok, result, _} =
          Ecto.Migrator.with_repo(ThreatShield.Repo, fn _ ->
            ThreatShield.DemoData.create(password)
          end)

        case result do
          {:ok, status} -> IO.puts("Demo data: #{status}")
          {:error, message} -> raise "Demo data: #{message}"
        end
    end
  end

  defp repos do
    Application.fetch_env!(@app, :ecto_repos)
  end

  defp load_app do
    Application.load(@app)
  end
end
