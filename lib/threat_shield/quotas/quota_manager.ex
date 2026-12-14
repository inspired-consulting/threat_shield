defmodule ThreatShield.Quotas.QuotaManager do
  @moduledoc """
  Responsible for managing quotas for organisations and users.
  """

  import Ecto.Query, warn: false

  alias ThreatShield.Quotas.QuotaUsage
  alias ThreatShield.Repo

  alias ThreatShield.Accounts.{User, Organisation}

  def get_usage(%Organisation{} = org, quota_type) do
    start = start_time(quota_type)

    query =
      from q in QuotaUsage,
        where:
          q.organisation_id == ^org.id and q.quota_type == ^quota_type and q.timestamp >= ^start

    Repo.aggregate(query, :sum, :amount) || 0.0
  end

  def check_quota(%Organisation{} = org, quota_type, amount \\ 1.0) do
    already_used = get_usage(org, quota_type)
    quota = org.quotas[quota_type] || 0.0

    if already_used + amount > quota do
      {:error, :quota_exceeded}
    else
      {:ok, :quota_available}
    end
  end

  @doc """
  Checks the right and the quotas, and records the usage if it is allowed.

  There are two limits: the quota of the organisation, and the quota of the user for all
  organisations together (`:user_quotas` in the configuration).

  The rows of the organisation and the user are locked until the usage is recorded, so
  that parallel requests cannot exceed a quota. The role and the quota are read from the
  database, as the caller may hold old data.
  """
  def use_quota(%User{} = user, %Organisation{} = org, right, quota_type, amount, message \\ nil) do
    Repo.transaction(fn ->
      with %Organisation{} = org <- get_and_lock(org.id, user.id, right),
           {:ok, :quota_available} <- check_quota(org, quota_type, amount),
           {:ok, :quota_available} <- check_user_quota(user, quota_type, amount),
           {:ok, usage} <- add_usage(org, user, quota_type, amount, message) do
        usage
      else
        nil -> Repo.rollback(:not_allowed)
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  end

  defp get_and_lock(org_id, user_id, right) do
    Organisation.get(org_id)
    |> Organisation.for_user(user_id, right)
    |> lock([organisation: o, user: u], fragment("FOR NO KEY UPDATE OF ?, ?", o, u))
    |> Repo.one()
  end

  defp check_user_quota(%User{} = user, quota_type, amount) do
    quota = Application.fetch_env!(:threat_shield, :user_quotas) |> Map.fetch!(quota_type)

    if get_user_usage(user, quota_type) + amount > quota do
      {:error, :quota_exceeded}
    else
      {:ok, :quota_available}
    end
  end

  defp get_user_usage(%User{} = user, quota_type) do
    start = start_time(quota_type)

    query =
      from q in QuotaUsage,
        where: q.user_id == ^user.id and q.quota_type == ^quota_type and q.timestamp >= ^start

    Repo.aggregate(query, :sum, :amount) || 0.0
  end

  def add_usage(%Organisation{} = org, %User{} = user, quota_type, amount, message \\ nil) do
    %QuotaUsage{
      organisation: org,
      user: user,
      quota_type: quota_type,
      amount: amount,
      message: message,
      timestamp: DateTime.utc_now()
    }
    |> Repo.insert()
  end

  defp start_time(quota_type) when is_atom(quota_type) do
    case quota_type do
      :ai_requests_per_month -> DateTime.shift(DateTime.utc_now(), month: -1)
      _ -> DateTime.new!(Date.utc_today(), ~T[00:00:00.000000])
    end
  end

  defp start_time(quota_type) when is_binary(quota_type) do
    start_time(String.to_existing_atom(quota_type))
  end
end
