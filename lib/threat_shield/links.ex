defmodule ThreatShield.Links do
  @moduledoc """
  Sets the many-to-many links of threats and assets, see `docs/specs/data-model.md`.

  The links are given as lists of ids, for example `"component_ids"`. A missing list keeps the
  links, an empty list removes them. All linked entities must belong to the organisation.
  """

  import Ecto.Query, only: [from: 2]

  alias Ecto.Changeset
  alias ThreatShield.Repo

  # the largest value of the database type bigint
  @max_id 9_223_372_036_854_775_807

  @doc """
  Replaces the links of `assoc` with the entities of `schema` whose ids are in `attrs` under
  `field`, for example `:component_ids`. The association of the changeset's data must be
  loaded, or the entity must be new.
  """
  def put(%Changeset{} = changeset, attrs, field, assoc, schema, org_id) do
    case fetch(attrs, field) do
      :absent ->
        changeset

      {:ok, ids} ->
        with {:ok, ids} <- cast_ids(ids),
             entities = load(schema, ids, org_id),
             true <- length(entities) == length(ids) do
          Changeset.put_assoc(changeset, assoc, entities)
        else
          _ -> Changeset.add_error(changeset, field, "must be ids of this organisation")
        end
    end
  end

  defp fetch(attrs, field) do
    cond do
      Map.has_key?(attrs, to_string(field)) -> {:ok, attrs[to_string(field)]}
      Map.has_key?(attrs, field) -> {:ok, attrs[field]}
      true -> :absent
    end
  end

  # A form sends an empty value, so that the list exists also without a selection.
  defp cast_ids(nil), do: {:ok, []}

  defp cast_ids(ids) when is_list(ids) do
    ids
    |> Enum.reject(&(&1 == ""))
    |> Enum.reduce_while({:ok, []}, fn id, {:ok, acc} ->
      case Ecto.Type.cast(:id, id) do
        {:ok, id} when id in 1..@max_id//1 -> {:cont, {:ok, [id | acc]}}
        _ -> {:halt, :error}
      end
    end)
    |> case do
      {:ok, ids} -> {:ok, ids |> Enum.reverse() |> Enum.uniq()}
      :error -> :error
    end
  end

  defp cast_ids(_ids), do: :error

  defp load(schema, ids, org_id),
    do: Repo.all(from e in schema, where: e.id in ^ids and e.organisation_id == ^org_id)

  @doc """
  The ids of the linked entities, for JSON and forms.
  """
  def ids(entities) when is_list(entities), do: entities |> Enum.map(& &1.id) |> Enum.sort()
end
