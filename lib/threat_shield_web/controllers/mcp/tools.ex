defmodule ThreatShieldWeb.Mcp.Tools do
  @moduledoc """
  The tools of the MCP endpoint. They do the same as the REST API.

  A client sees the writing tools only if its token and the role of its user allow them.
  """

  alias ThreatShield.ApiTokens.ApiToken
  alias ThreatShield.Members.Rights
  alias ThreatShield.Owner
  alias ThreatShield.Scope
  alias ThreatShieldWeb.Api.{Entities, EntityJSON, Errors, OpenApi}

  @kind_names Map.new(Entities.kinds(), &{to_string(&1), &1})

  @doc """
  The definitions of the tools that the client may use, always in the same order.
  """
  def list(%ApiToken{} = token, %Scope{} = scope) do
    for {name, action} <- tools(), allowed(action, token, scope) == :ok do
      name |> definition(action) |> Map.put(:name, name)
    end
  end

  @doc """
  Calls a tool. Returns `{:ok, data}`, `{:error, message}` with a text for the AI model, or
  `:unknown_tool`.
  """
  def call(%ApiToken{} = token, %Scope{} = scope, name, arguments) when is_map(arguments) do
    case List.keyfind(tools(), name, 0) do
      nil ->
        :unknown_tool

      {^name, action} ->
        with :ok <- allowed(action, token, scope),
             :ok <- check_names(definition(name, action).inputSchema, arguments),
             {:ok, data} <- run(action, scope, arguments) do
          {:ok, data}
        else
          {:error, message} when is_binary(message) -> {:error, message}
          {:error, reason} -> {:error, error_text(reason)}
        end
    end
  end

  defp tools() do
    [{"get_organisation", :organisation}, {"list_entities", :list}, {"get_entity", :get}] ++
      for kind <- Entities.kinds(), action <- [:create, :update, :delete] do
        {"#{action}_#{kind}", {action, kind}}
      end
  end

  defp allowed({_action, _kind}, %ApiToken{read_only: true}, _scope),
    do: {:error, "The API token is read-only."}

  defp allowed({action, kind}, _token, scope) do
    if Rights.may?(scope, Entities.right(action, kind)), do: :ok, else: {:error, :forbidden}
  end

  defp allowed(_reading, _token, _scope), do: :ok

  # definitions

  defp definition(_name, :organisation) do
    %{
      title: "Read the organisation",
      description:
        "Returns the name, the location, the attributes, the members, and the risk scale of " <>
          "the organisation. The id of a member is the value for owner_member_id. The risk " <>
          "scale names the levels 1 to 5 of likelihood and impact.",
      inputSchema: %{type: "object", properties: %{}, additionalProperties: false},
      annotations: %{readOnlyHint: true, openWorldHint: false}
    }
  end

  defp definition(_name, :list) do
    filters =
      for kind <- Entities.kinds(), {filter, type} <- Entities.filters(kind) do
        {to_string(filter), type, kind}
      end

    properties =
      filters
      |> Enum.group_by(fn {filter, _type, _kind} -> filter end)
      |> Map.new(fn {filter, uses} -> {filter, filter_schema(uses)} end)

    %{
      title: "List entities",
      description:
        "Lists components (systems), assets, threats, risks, or mitigations of the organisation, " <>
          "page by page. A threat can be linked to several components and assets, an asset to " <>
          "several components. A risk belongs to a threat. A mitigation can reduce several risks.",
      inputSchema: %{
        type: "object",
        properties:
          Map.merge(properties, %{
            "kind" => kind_schema(),
            "page" => %{type: "integer", minimum: 1, default: 1},
            "page_size" => %{type: "integer", minimum: 1, maximum: 100, default: 50}
          }),
        required: ["kind"],
        additionalProperties: false
      },
      annotations: %{readOnlyHint: true, openWorldHint: false}
    }
  end

  defp definition(_name, :get) do
    %{
      title: "Read one entity",
      description: "Returns one component (system), asset, threat, risk, or mitigation.",
      inputSchema: %{
        type: "object",
        properties: %{"kind" => kind_schema(), "id" => %{type: "integer"}},
        required: ["kind", "id"],
        additionalProperties: false
      },
      annotations: %{readOnlyHint: true, openWorldHint: false}
    }
  end

  defp definition(_name, {:create, kind}) do
    %{
      title: "Create: #{kind}",
      description: "Creates one entity of the kind #{kind} and returns it.",
      inputSchema: OpenApi.input_schema(:create, kind),
      annotations: %{readOnlyHint: false, destructiveHint: false, openWorldHint: false}
    }
  end

  defp definition(_name, {:update, kind}) do
    schema = OpenApi.input_schema(:update, kind)

    %{
      title: "Update: #{kind}",
      description:
        "Changes the given fields of one entity of the kind #{kind} and returns it. " <>
          "The old values are overwritten.",
      inputSchema:
        schema
        |> Map.put(:properties, Map.put(schema.properties, "id", %{type: "integer"}))
        |> Map.put(:required, ["id"]),
      annotations: %{
        readOnlyHint: false,
        destructiveHint: true,
        idempotentHint: true,
        openWorldHint: false
      }
    }
  end

  defp definition(_name, {:delete, kind}) do
    %{
      title: "Delete: #{kind}",
      description:
        "Deletes one entity of the kind #{kind}. It cannot be restored. " <>
          OpenApi.deletes(kind |> to_string() |> String.capitalize()),
      inputSchema: %{
        type: "object",
        properties: %{"id" => %{type: "integer"}},
        required: ["id"],
        additionalProperties: false
      },
      annotations: %{
        readOnlyHint: false,
        destructiveHint: true,
        idempotentHint: true,
        openWorldHint: false
      }
    }
  end

  defp filter_schema([{_filter, :id, _kind} | _] = uses) do
    kinds = for {_filter, _type, kind} <- uses, do: kind
    %{type: "integer", description: "Filter, only for: #{join(kinds)}"}
  end

  defp filter_schema([{_filter, :boolean, kind} | _]),
    do: %{type: "boolean", description: "Filter, only for: #{kind}. true: only systems"}

  defp filter_schema([{_filter, :key, _kind} | _]),
    do: %{type: "string", description: "Filter: the readable key, for example R-01"}

  defp filter_schema(uses) do
    values = for {_filter, values, kind} <- uses, do: "#{kind} (#{join(values)})"
    %{type: "string", description: "Filter, only for: #{Enum.join(values, "; ")}"}
  end

  defp kind_schema(), do: %{type: "string", enum: Entities.kinds()}
  defp join(names), do: Enum.map_join(names, ", ", &to_string/1)

  # calls

  # The values are checked later. A wrong name would be ignored silently otherwise.
  defp check_names(schema, arguments) do
    unknown = for {name, _} <- arguments, not is_map_key(schema.properties, name), do: name
    missing = for name <- Map.get(schema, :required, []), is_nil(arguments[name]), do: name

    case {unknown, missing} do
      {[], []} -> :ok
      {[], _} -> {:error, "Missing arguments: #{Enum.join(missing, ", ")}"}
      _ -> {:error, "Unknown arguments: #{Enum.join(unknown, ", ")}"}
    end
  end

  defp run(:organisation, %{user: user, organisation: organisation}, _arguments),
    do: {:ok, EntityJSON.organisation(organisation, Owner.options(user, organisation.id))}

  defp run(:list, scope, arguments) do
    {kind, params} = Map.pop(arguments, "kind")
    # AI models often send null for an argument that they do not use
    params = Map.reject(params, fn {_, value} -> is_nil(value) end)

    with {:ok, kind} <- parse_kind(kind),
         {:ok, page} <- Entities.list(scope, kind, params) do
      {:ok, EntityJSON.page(page)}
    end
  end

  defp run(:get, scope, %{"kind" => kind, "id" => id}) do
    with {:ok, kind} <- parse_kind(kind), do: scope |> Entities.get(kind, id) |> to_data()
  end

  defp run({:create, kind}, scope, arguments),
    do: scope |> Entities.create(kind, arguments) |> to_data()

  defp run({:update, kind}, scope, %{"id" => id} = arguments),
    do: scope |> Entities.update(kind, id, Map.delete(arguments, "id")) |> to_data()

  defp run({:delete, kind}, scope, %{"id" => id}) do
    with {:ok, entity} <- Entities.delete(scope, kind, id) do
      data = EntityJSON.data(entity)
      {:ok, %{deleted: Map.take(data, [:id, :key, :name]) |> Map.put(:kind, kind)}}
    end
  end

  defp to_data({:ok, entity}), do: {:ok, EntityJSON.data(entity)}
  defp to_data(error), do: error

  defp parse_kind(kind) when is_map_key(@kind_names, kind), do: {:ok, @kind_names[kind]}
  defp parse_kind(_kind), do: {:error, "The kind must be one of: #{join(Entities.kinds())}"}

  defp error_text(reason) do
    case Errors.describe(reason) do
      {_status, message, nil} -> message
      {_status, message, fields} -> message <> " " <> Jason.encode!(fields)
    end
  end
end
