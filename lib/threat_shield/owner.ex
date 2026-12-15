defmodule ThreatShield.Owner do
  @moduledoc """
  The owner of an entity: a member of the organisation (`owner_member_id`) or a free text
  (`owner_text`), such as a role. See ADR 0006.

  When the member leaves the organisation, the database removes the reference, and the entity
  has no owner.
  """

  import Ecto.Query, only: [from: 2]

  alias Ecto.Changeset
  alias ThreatShield.Accounts.{Membership, User}
  alias ThreatShield.Repo

  # the largest value of the database type bigint
  @max_id 9_223_372_036_854_775_807

  @doc """
  Sets the member from `owner_member_id` in `attrs`, after a check that the member belongs to
  the organisation. A missing field keeps the member, `nil` or `""` removes it. Call it after
  the changeset has cast `owner_text`.
  """
  def put(%Changeset{} = changeset, attrs, org_id) do
    changeset
    |> put_member(attrs, org_id)
    |> validate_one()
  end

  defp put_member(changeset, attrs, org_id) do
    case fetch(attrs) do
      :absent ->
        changeset

      {:ok, value} when value in [nil, ""] ->
        Changeset.put_change(changeset, :owner_member_id, nil)

      {:ok, value} ->
        with {:ok, id} when id in 1..@max_id//1 <- Ecto.Type.cast(:id, value),
             true <- member?(id, org_id) do
          Changeset.put_change(changeset, :owner_member_id, id)
        else
          _ -> Changeset.add_error(changeset, :owner_member_id, "is not a member")
        end
    end
  end

  defp fetch(attrs) do
    cond do
      Map.has_key?(attrs, "owner_member_id") -> {:ok, attrs["owner_member_id"]}
      Map.has_key?(attrs, :owner_member_id) -> {:ok, attrs[:owner_member_id]}
      true -> :absent
    end
  end

  defp member?(id, org_id),
    do: Repo.exists?(from m in Membership, where: m.id == ^id and m.organisation_id == ^org_id)

  defp validate_one(changeset) do
    if Changeset.get_field(changeset, :owner_member_id) &&
         Changeset.get_field(changeset, :owner_text) do
      Changeset.add_error(changeset, :owner_text, "choose a member or enter a text, not both")
    else
      changeset
    end
  end

  @doc """
  The members of the organisation as options for a form: `{name, membership id}`. Empty if
  the actor is not a member.
  """
  def options(%User{id: user_id}, org_id) do
    from(m in Membership, as: :membership, where: m.organisation_id == ^org_id, preload: :user)
    |> Membership.for_user(user_id)
    |> Repo.all()
    |> Enum.map(&{name(&1.user), &1.id})
    |> Enum.sort_by(fn {name, _id} -> String.downcase(name) end)
  end

  @doc """
  The name of a user: first and last name, or the email address if there is no name.
  """
  def name(%User{} = user) do
    case [user.first_name, user.last_name] |> Enum.reject(&(&1 in [nil, ""])) do
      [] -> user.email
      names -> Enum.join(names, " ")
    end
  end

  @doc """
  The name of the owner, or `nil` if the entity has none. The member must be preloaded with
  its user, see `preload/1`.
  """
  def label(%{owner_member: %Membership{user: %User{} = user}}), do: name(user)
  def label(%{owner_text: text}) when is_binary(text), do: text
  def label(_entity), do: nil

  @doc """
  The preload of the owner, for queries and for `Repo.preload/2`.
  """
  def preload(), do: [owner_member: :user]
end
