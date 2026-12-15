defmodule ThreatShield.Mitigations do
  @moduledoc """
  The Mitigations context. A mitigation belongs to the organisation and is linked to any number
  of its risks, see `ThreatShield.Links`.
  """

  import Ecto.Query, warn: false
  alias ThreatShield.Accounts.{User, Organisation}
  alias ThreatShield.Keys
  alias ThreatShield.Links
  alias ThreatShield.Owner
  alias ThreatShield.Page
  alias ThreatShield.Repo
  alias ThreatShield.Risks.Risk
  alias ThreatShield.Scope

  alias ThreatShield.Mitigations.Mitigation

  @doc """
  Gets a mitigation with its risks and its organisation.

  Raises `Ecto.NoResultsError` if the user may not see it.
  """
  def get_mitigation!(%User{id: user_id}, id) do
    Mitigation.get(id)
    |> Mitigation.for_user(user_id)
    |> Mitigation.preload_membership()
    |> Mitigation.with_links()
    |> Repo.one!()
  end

  def get_all_mitigations(%User{id: user_id}, org_id) do
    Mitigation.from()
    |> Mitigation.for_user(user_id)
    |> Mitigation.where_organisation(org_id)
    |> Mitigation.with_links()
    |> order_by([mitigation: m], m.id)
    |> Repo.all()
  end

  @doc """
  The mitigations that are linked to the risk.
  """
  def list_for_risk(%User{id: user_id}, %Risk{id: risk_id, organisation_id: org_id}) do
    Mitigation.from()
    |> Mitigation.for_user(user_id)
    |> Mitigation.where_organisation(org_id)
    |> Mitigation.where_risk(risk_id)
    |> Mitigation.with_links()
    |> order_by([mitigation: m], m.id)
    |> Repo.all()
  end

  @doc """
  Returns one page of the mitigations of the organisation of the scope. `filters` is a keyword
  list of fields and values; `risk_id` finds the mitigations that are linked to the risk.
  """
  def list_page(%Scope{} = scope, filters, page, page_size) do
    {risk_id, filters} = Keyword.pop(filters, :risk_id)

    scope
    |> scope_query(Mitigation.from())
    |> where(^filters)
    |> then(&if(risk_id, do: Mitigation.where_risk(&1, risk_id), else: &1))
    |> Page.fetch(page, page_size)
  end

  @doc """
  Returns `{:ok, mitigation}` if the mitigation belongs to the organisation of the scope, else
  `{:error, :not_found}`.
  """
  def fetch_mitigation(%Scope{} = scope, id) do
    case scope |> scope_query(Mitigation.get(id)) |> Repo.one() do
      nil -> {:error, :not_found}
      mitigation -> {:ok, mitigation}
    end
  end

  defp scope_query(%Scope{user: user, organisation: organisation}, query) do
    query
    |> Mitigation.for_user(user.id)
    |> Mitigation.where_organisation(organisation.id)
    |> Mitigation.with_links()
  end

  def count_all_mitigations(%Organisation{id: org_id}) do
    Mitigation.from()
    |> Mitigation.where_organisation(org_id)
    |> Repo.aggregate(:count, :id)
  end

  @doc """
  A new mitigation for the form, linked to the risk if one is given.
  """
  def prepare_mitigation(risk \\ nil) do
    %Mitigation{risks: if(risk, do: [risk], else: []), owner_member: nil}
  end

  @doc """
  Creates a mitigation in the organisation. With the option `auto_key: true`, it gets the next
  key if it has none.

  `attrs` links it with `risk_ids`, see `ThreatShield.Links`, and names an owner with
  `owner_member_id`, see `ThreatShield.Owner`.
  """
  def create_mitigation(%User{id: user_id}, %Organisation{id: org_id}, attrs \\ %{}, opts \\ []) do
    Repo.transaction(fn ->
      Organisation.get(org_id)
      |> Organisation.for_user(user_id, :create_mitigation)
      |> Repo.one!()

      %Mitigation{organisation_id: org_id, risks: []}
      |> Mitigation.changeset(attrs)
      |> Owner.put(attrs, org_id)
      |> Links.put(attrs, :risk_ids, :risks, Risk, org_id)
      |> Keys.insert_or_rollback(org_id, opts)
      |> Repo.preload([risks: :threat] ++ Owner.preload(), force: true)
    end)
  end

  @doc """
  Updates a mitigation. `risk_ids` in `attrs` replace its links.
  """
  def update_mitigation(%User{id: user_id}, %Mitigation{id: mitigation_id}, attrs) do
    Repo.transaction(fn ->
      %Mitigation{organisation_id: org_id} =
        mitigation =
        Mitigation.get(mitigation_id)
        |> Mitigation.for_user(user_id, :edit_mitigation)
        |> Repo.one!()
        |> Repo.preload(:risks)

      mitigation
      |> Mitigation.changeset(attrs)
      |> Owner.put(attrs, org_id)
      |> Links.put(attrs, :risk_ids, :risks, Risk, org_id)
      |> Keys.update_or_rollback()
      |> Repo.preload([risks: :threat] ++ Owner.preload(), force: true)
    end)
  end

  @doc """
  Creates a mitigation with the given name and description, and the next key, linked to the risk.
  """
  def add_mitigation_with_name_and_description(%User{} = user, %Risk{} = risk, name, description) do
    attrs = %{name: name, description: description, risk_ids: [risk.id]}
    create_mitigation(user, %Organisation{id: risk.organisation_id}, attrs, auto_key: true)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking mitigation changes.
  """
  def change_mitigation(%Mitigation{} = mitigation, attrs \\ %{}) do
    Mitigation.changeset(mitigation, attrs)
  end

  def delete_mitigation_by_id!(%User{id: user_id}, id) do
    Mitigation.get(id)
    |> Mitigation.for_user(user_id, :delete_mitigation)
    |> Mitigation.select()
    |> Repo.delete_all()
  end
end
