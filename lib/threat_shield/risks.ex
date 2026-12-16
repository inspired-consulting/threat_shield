defmodule ThreatShield.Risks do
  @moduledoc """
  The Risks context.
  """

  import Ecto.Query, warn: false
  alias ThreatShield.Keys
  alias ThreatShield.Owner
  alias ThreatShield.Page
  alias ThreatShield.Repo
  alias ThreatShield.Scope
  alias ThreatShield.Accounts.{Membership, User}

  alias ThreatShield.Risks.{Risk, RiskScale}
  alias ThreatShield.Threats.Threat

  def get_risk!(%User{id: user_id}, risk_id) do
    Risk.get(risk_id)
    |> Risk.for_user(user_id)
    |> Risk.preload_threat()
    |> Risk.preload_membership()
    |> Risk.with_organisation()
    |> Risk.with_org_components()
    |> Risk.with_mitigations()
    |> Risk.with_owner()
    |> Repo.one!()
  end

  def get_all_risks(%User{id: user_id}, org_id) do
    Risk.all()
    |> Risk.for_user(user_id)
    |> Risk.where_organisation(org_id)
    |> Risk.preload_threat()
    |> Risk.with_owner()
    |> Repo.all()
  end

  @doc """
  The risks of the organisation as options for a form: `{"R-01 Name (threat)", id}`.
  """
  def list_risk_options(%User{} = user, org_id) do
    user
    |> get_all_risks(org_id)
    |> Enum.map(fn %Risk{} = risk ->
      key = if risk.key, do: risk.key <> " ", else: ""
      {"#{key}#{risk.name} (#{risk.threat.name})", risk.id}
    end)
    |> Enum.sort_by(fn {label, _id} -> String.downcase(label) end)
  end

  @doc """
  Returns one page of the risks of the organisation of the scope. `filters` is a keyword
  list of fields and values.
  """
  def list_page(%Scope{} = scope, filters, page, page_size) do
    scope
    |> scope_query(Risk.all())
    |> where(^filters)
    |> Page.fetch(page, page_size)
  end

  @doc """
  Returns `{:ok, risk}` if the risk belongs to the organisation of the scope, else
  `{:error, :not_found}`.
  """
  def fetch_risk(%Scope{} = scope, id) do
    case scope |> scope_query(Risk.get(id)) |> Repo.one() do
      nil -> {:error, :not_found}
      risk -> {:ok, risk}
    end
  end

  defp scope_query(%Scope{user: user, organisation: organisation}, query) do
    query
    |> Risk.for_user(user.id)
    |> Risk.where_organisation(organisation.id)
    |> Risk.with_owner()
    |> preload([organisation: o], organisation: o)
  end

  @doc """
  Creates a risk. With the option `auto_key: true`, it gets the next key if it has none.

  `attrs` can name an owner with `owner_member_id`, see `ThreatShield.Owner`.
  """
  def create_risk(%User{id: user_id}, threat_id, attrs \\ %{}, opts \\ []) do
    Repo.transaction(fn ->
      threat =
        Threat.get(threat_id)
        |> Threat.for_user(user_id, :create_risk)
        |> Repo.one!()

      %Risk{organisation_id: threat.organisation_id}
      |> Risk.changeset(attrs)
      |> Owner.put(attrs, threat.organisation_id)
      |> Ecto.Changeset.put_assoc(:threat, threat)
      |> Keys.insert_or_rollback(threat.organisation_id, opts)
      |> Repo.preload([:organisation | Owner.preload()])
    end)
  end

  def update_risk(%User{id: user_id}, %Risk{id: risk_id} = risk, attrs) do
    Repo.transaction(fn ->
      current =
        Risk.get(risk_id)
        |> Risk.for_user(user_id, :edit_risk)
        |> Repo.one!()

      # The given risk can be older than the row, for example than a key, an owner, or an
      # acceptance that somebody else has set. So the changes are computed against the row;
      # the given risk only adds its preloads.
      risk
      |> struct(Map.take(current, Risk.__schema__(:fields)))
      |> Risk.changeset(attrs)
      |> Owner.put(attrs, current.organisation_id)
      |> Keys.update_or_rollback()
      |> Repo.preload(Owner.preload(), force: true)
    end)
  end

  @doc """
  Accepts a risk until a date, with a reason (`acceptance_reason`, `accepted_until`). Needs the
  right `:accept_risk`. The risk must be rated, and its level must be acceptable on the risk
  scale of the organisation, see `ThreatShield.Risks.Risk.acceptance_changeset/3`.
  """
  def accept_risk(%User{} = user, %Risk{id: risk_id}, attrs) do
    Repo.transaction(fn ->
      risk =
        Risk.get(risk_id)
        |> Risk.for_user(user.id, :accept_risk)
        |> Repo.one!()
        |> Repo.preload(:organisation)

      membership =
        Repo.get_by!(Membership, user_id: user.id, organisation_id: risk.organisation_id)

      risk
      |> Risk.acceptance_changeset(attrs,
        by: membership,
        name: Owner.name(user),
        scale: RiskScale.of(risk.organisation),
        now: DateTime.utc_now()
      )
      |> Repo.update()
      |> case do
        {:ok, risk} -> Repo.preload(risk, Owner.preload())
        {:error, changeset} -> Repo.rollback(changeset)
      end
    end)
  end

  @doc """
  Withdraws the acceptance of a risk and reopens it. Needs the right `:accept_risk`.
  """
  def withdraw_acceptance(%User{id: user_id}, %Risk{id: risk_id}) do
    Risk.get(risk_id)
    |> Risk.for_user(user_id, :accept_risk)
    |> Repo.one!()
    |> Risk.withdraw_acceptance_changeset()
    |> Repo.update()
  end

  @doc """
  Reopens the risks whose acceptance has ended before `today`: their status becomes
  "assessed". The acceptance stays, so the pages can show when it expired.

  Runs without a user, as a job of `ThreatShield.Periodically`.
  """
  def reopen_expired_acceptances(%Date{} = today \\ Date.utc_today()) do
    from(r in Risk,
      where: r.status == :closed and r.treatment == :accept and r.accepted_until < ^today
    )
    |> Repo.update_all(set: [status: :assessed, updated_at: NaiveDateTime.utc_now(:second)])
  end

  def delete_risk_by_id!(%User{id: user_id}, id) do
    Risk.get(id)
    |> Risk.for_user(user_id, :delete_risk)
    |> Risk.select()
    |> Repo.delete_all()
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking risk changes.

  ## Examples

      iex> change_risk(risk)
      %Ecto.Changeset{data: %Risk{}}

  """
  def change_risk(%Risk{} = risk, attrs \\ %{}) do
    Risk.changeset(risk, attrs)
  end
end
