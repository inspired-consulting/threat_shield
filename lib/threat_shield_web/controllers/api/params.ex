defmodule ThreatShieldWeb.Api.Params do
  @moduledoc """
  Checks the parameters of API requests.
  """

  alias ThreatShield.Keys
  alias ThreatShield.Members.Rights
  alias ThreatShield.Scope

  # the largest value of the database type bigint
  @max_id 9_223_372_036_854_775_807
  @default_page_size 50
  @max_page_size 100
  @max_page 1_000_000

  @doc """
  Reads the filters and the page of a list request.

  `filters` defines the allowed filters: `:id`, `:key`, `:boolean`, or a list of allowed values (atoms).
  Returns `{:ok, filters, page, page_size}`. An unknown parameter is an error, because the
  client would get unfiltered data otherwise.
  """
  def list_params(query_params, filters) do
    known = ["page", "page_size" | Enum.map(filters, fn {key, _} -> to_string(key) end)]

    with [] <- Map.keys(query_params) -- known,
         {:ok, page} <- number(query_params, "page", 1, @max_page),
         {:ok, page_size} <- number(query_params, "page_size", @default_page_size, @max_page_size),
         {:ok, filters} <- parse_filters(query_params, filters) do
      {:ok, filters, page, page_size}
    else
      [unknown | _] -> bad_request("Unknown parameter: #{unknown}")
      error -> error
    end
  end

  defp number(params, key, default, max) do
    case parse_integer(Map.get(params, key, default)) do
      {:ok, number} when number in 1..max//1 -> {:ok, number}
      _ -> bad_request("#{key} must be a number from 1 to #{max}.")
    end
  end

  defp parse_filters(params, filters) do
    Enum.reduce_while(filters, {:ok, []}, fn {key, type}, {:ok, acc} ->
      case Map.fetch(params, to_string(key)) do
        :error -> {:cont, {:ok, acc}}
        {:ok, value} -> add_filter(acc, key, parse_filter(value, type))
      end
    end)
  end

  defp add_filter(acc, key, {:ok, value}), do: {:cont, {:ok, [{key, value} | acc]}}

  defp add_filter(_acc, key, :error),
    do: {:halt, bad_request("The value of #{key} is not valid.")}

  defp parse_filter(value, :id), do: parse_id(value)
  defp parse_filter(value, :key) when is_binary(value), do: {:ok, Keys.normalize(value)}
  defp parse_filter(_value, :key), do: :error
  defp parse_filter(value, :boolean) when value in [true, "true"], do: {:ok, true}
  defp parse_filter(value, :boolean) when value in [false, "false"], do: {:ok, false}
  defp parse_filter(_value, :boolean), do: :error

  defp parse_filter(value, allowed) when is_list(allowed) do
    case Enum.find(allowed, &(to_string(&1) == value)) do
      nil -> :error
      found -> {:ok, found}
    end
  end

  @doc """
  Parses the id of an entity, from a path or a JSON body.
  """
  def parse_id(value) do
    case parse_integer(value) do
      {:ok, id} when id in 1..@max_id//1 -> {:ok, id}
      _ -> :error
    end
  end

  defp parse_integer(value) when is_integer(value), do: {:ok, value}

  defp parse_integer(value) when is_binary(value) do
    case Integer.parse(value) do
      {number, ""} -> {:ok, number}
      _ -> :error
    end
  end

  defp parse_integer(_value), do: :error

  @doc """
  Loads the entity of the path with a function of a context, see `Assets.fetch_asset/2`.
  """
  def fetch(%Scope{} = scope, id, fetch_fun) do
    case parse_id(id) do
      {:ok, id} -> fetch_fun.(scope, id)
      :error -> {:error, :not_found}
    end
  end

  @doc """
  Loads an entity that the body refers to with an id, for example with `"component_id"`.
  Returns `{:ok, nil}` if the body has no such id.
  """
  def fetch_reference(%Scope{} = scope, body, field, fetch_fun) do
    with id when not is_nil(id) <- body[field],
         {:ok, entity} <- fetch(scope, id, fetch_fun) do
      {:ok, entity}
    else
      nil -> {:ok, nil}
      {:error, :not_found} -> {:error, {:invalid_reference, field}}
    end
  end

  @doc """
  Like `fetch_reference/4`, but the id is required.
  """
  def fetch_parent(%Scope{} = scope, body, field, fetch_fun) do
    case fetch_reference(scope, body, field, fetch_fun) do
      {:ok, nil} -> {:error, {:invalid_reference, field}}
      result -> result
    end
  end

  @doc """
  Checks the right for a clear error message. The contexts check it again.
  """
  def check_right(%Scope{} = scope, right) do
    if Rights.may?(scope, right), do: :ok, else: {:error, :forbidden}
  end

  defp bad_request(message), do: {:error, {:bad_request, message}}
end
