defmodule ThreatShield.Page do
  @moduledoc """
  One page of a list, ordered by id.
  """
  import Ecto.Query

  alias ThreatShield.Repo

  @enforce_keys [:entries, :page, :page_size, :total]
  defstruct [:entries, :page, :page_size, :total]

  @doc """
  Reads one page of the query. The first page has the number 1.
  """
  def fetch(query, page, page_size) when page >= 1 and page_size >= 1 do
    entries =
      query
      |> order_by([e], asc: e.id)
      |> limit(^page_size)
      |> offset(^((page - 1) * page_size))
      |> Repo.all()

    %__MODULE__{
      entries: entries,
      page: page,
      page_size: page_size,
      total: query |> exclude(:preload) |> Repo.aggregate(:count)
    }
  end
end
