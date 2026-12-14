defmodule ThreatShield.Keys do
  @moduledoc """
  Readable, stable keys of the entities, such as `R-01`. See `docs/specs/data-model.md`.

  A key is optional, unique per organisation and kind of entity, and cannot be changed once it
  is set. The app suggests the next number. A counter remembers the highest number, so the
  number of a deleted entity is not suggested again.
  """

  import Ecto.Query, only: [from: 2]

  alias Ecto.Changeset
  alias ThreatShield.Accounts.{Organisation, User}
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Components.Component
  alias ThreatShield.Mitigations.Mitigation
  alias ThreatShield.Repo
  alias ThreatShield.Risks.Risk
  alias ThreatShield.Threats.Threat

  @prefixes %{Component => "C", Asset => "A", Threat => "T", Risk => "R", Mitigation => "M"}

  @max_length 20
  # Longer numbers are not counted, for example a key with a date and a time.
  @max_digits 9

  def max_length(), do: @max_length

  @doc """
  Brings a key into the stored form. So `r-01` and `R-01` are the same key.
  """
  def normalize(key) when is_binary(key), do: key |> String.trim() |> String.upcase(:ascii)

  @doc """
  Checks the field `:key` of a changeset that has cast it already.
  """
  def validate(%Changeset{} = changeset) do
    changeset
    |> Changeset.update_change(:key, &(&1 && normalize(&1)))
    |> Changeset.validate_format(:key, ~r/\A[A-Z][A-Z0-9-]*\z/,
      message: "must start with a letter and have only letters, digits, and hyphens"
    )
    |> Changeset.validate_length(:key, max: @max_length)
    |> validate_unchanged()
    |> Changeset.unique_constraint([:organisation_id, :key],
      error_key: :key,
      message: "is already used"
    )
  end

  defp validate_unchanged(%Changeset{data: %{key: nil}} = changeset), do: changeset

  defp validate_unchanged(changeset) do
    case Changeset.fetch_change(changeset, :key) do
      {:ok, _} -> Changeset.add_error(changeset, :key, "cannot be changed")
      :error -> changeset
    end
  end

  @doc """
  Returns the next key for the form of a new entity, or `nil` if the user is not a member of
  the organisation. It does not reserve the key.
  """
  def suggest(%User{id: user_id}, organisation_id, schema) when is_map_key(@prefixes, schema) do
    member? = organisation_id |> Organisation.get() |> Organisation.for_user(user_id)

    if Repo.exists?(member?) do
      kind = kind(schema)

      last =
        Repo.one(
          from c in "key_counters",
            where: c.organisation_id == ^organisation_id and c.kind == ^kind,
            select: c.last_number
        )

      format(schema, (last || 0) + 1)
    end
  end

  @doc """
  Inserts an entity inside a transaction, see `Repo.insert_or_rollback/1`, and counts its key.
  With the option `auto_key: true`, an entity without a key gets the next one.
  """
  def insert_or_rollback(%Changeset{} = changeset, organisation_id, opts \\ []) do
    changeset =
      if opts[:auto_key] && is_nil(Changeset.get_field(changeset, :key)),
        do: put_next(changeset, organisation_id),
        else: changeset

    changeset |> Repo.insert_or_rollback() |> count(changeset)
  end

  @doc """
  Updates an entity inside a transaction, see `Repo.update_or_rollback/1`, and counts its key.
  """
  def update_or_rollback(%Changeset{} = changeset),
    do: changeset |> Repo.update_or_rollback() |> count(changeset)

  defp put_next(%Changeset{data: %schema{}} = changeset, organisation_id) do
    number = raise_counter(organisation_id, schema, inc: [last_number: 1])
    Changeset.put_change(changeset, :key, format(schema, number))
  end

  defp count(%schema{} = entity, %Changeset{changes: %{key: key}}) when is_binary(key) do
    with {:ok, number} <- number(schema, key) do
      raise_counter(entity.organisation_id, schema, number)
    end

    entity
  end

  defp count(entity, _changeset), do: entity

  # One statement, so that it is safe when several users save at the same time.
  defp raise_counter(organisation_id, schema, change) do
    {number, on_conflict} =
      case change do
        [inc: _] = update ->
          {1, update}

        number ->
          {number,
           from(c in "key_counters",
             update: [set: [last_number: fragment("GREATEST(?, ?)", c.last_number, ^number)]]
           )}
      end

    {1, [%{last_number: last_number}]} =
      Repo.insert_all(
        "key_counters",
        [%{organisation_id: organisation_id, kind: kind(schema), last_number: number}],
        on_conflict: on_conflict,
        conflict_target: [:organisation_id, :kind],
        returning: [:last_number]
      )

    last_number
  end

  defp number(schema, key) do
    with [prefix, digits] <- String.split(key, "-"),
         true <- prefix == @prefixes[schema] and String.length(digits) <= @max_digits,
         {number, ""} <- Integer.parse(digits) do
      {:ok, number}
    else
      _ -> :error
    end
  end

  defp format(schema, number),
    do: "#{@prefixes[schema]}-#{number |> to_string() |> String.pad_leading(2, "0")}"

  defp kind(schema), do: schema.__schema__(:source)
end
