defmodule ThreatShieldWeb.Api.OpenApi do
  @moduledoc """
  The OpenAPI description of the REST API, served at `/api/v1/openapi.json`.
  """

  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Keys
  alias ThreatShield.Mitigations.Mitigation
  alias ThreatShield.Risks.{Risk, RiskScale}
  alias ThreatShield.Components.Component

  @entities [
    {"Component", "components"},
    {"Asset", "assets"},
    {"Threat", "threats"},
    {"Risk", "risks"},
    {"Mitigation", "mitigations"}
  ]

  def document() do
    %{
      openapi: "3.1.0",
      info: %{
        title: "ThreatShield API",
        version: "1",
        description:
          "Read, create, update, and delete the entities of the threat model of one " <>
            "organisation. " <>
            "A system is a component. " <>
            "A personal API token selects the organisation and gives the rights of its user. " <>
            "Users create tokens on the page [API tokens](/users/api-tokens).\n\n" <>
            "Requests that you send from the documentation page read and change real data. " <>
            "Use a read-only token if you only want to try the API."
      },
      servers: [%{url: ThreatShieldWeb.Endpoint.url() <> "/api/v1"}],
      security: [%{token: []}],
      tags: tags(),
      paths: paths(),
      components: %{
        securitySchemes: %{token: %{type: "http", scheme: "bearer"}},
        schemas: schemas(),
        responses: %{
          Error: %{description: "Error", content: content(ref("Error"))}
        }
      }
    }
  end

  @doc """
  The schema of the fields that a client can set, without read-only fields. The MCP tools
  use it for their arguments.
  """
  def input_schema(action, kind) when action in [:create, :update] do
    name = kind |> to_string() |> String.capitalize()
    suffix = if action == :create, do: "Create", else: "Update"
    schema = Map.fetch!(schemas(), name <> suffix)

    properties = Map.reject(schema.properties, fn {_, field} -> field[:readOnly] end)
    Map.merge(schema, %{properties: properties, additionalProperties: false})
  end

  # The documentation page groups the operations by these names, in this order.
  defp tags() do
    for name <- ["Organisation" | Enum.map(@entities, &elem(&1, 0))], do: %{name: name}
  end

  defp paths() do
    for {name, path} <- @entities, into: %{"/organisation" => organisation_path()} do
      {"/" <> path, collection_path(name, path)}
    end
    |> Map.merge(
      for {name, path} <- @entities, into: %{} do
        {"/#{path}/{id}", entity_path(name)}
      end
    )
  end

  defp organisation_path() do
    %{
      get:
        operation(
          "Organisation",
          "getOrganisation",
          "Read the organisation",
          200,
          entity("Organisation")
        )
    }
  end

  defp collection_path(name, path) do
    page_parameters = [
      query("page", %{type: "integer", minimum: 1, default: 1}),
      query("page_size", %{type: "integer", minimum: 1, maximum: 100, default: 50})
    ]

    list =
      operation(name, "list#{name}s", "List the #{path}", 200, page(name))
      |> Map.put(
        :parameters,
        page_parameters ++ [query("key", %{type: "string"}) | filters(name)]
      )

    create =
      operation(name, "create#{name}", "Create: #{name}", 201, entity(name))
      |> Map.put(:requestBody, body(ref(name <> "Create")))

    %{get: list, post: create}
  end

  defp entity_path(name) do
    %{
      parameters: [%{name: "id", in: "path", required: true, schema: %{type: "integer"}}],
      get: operation(name, "get#{name}", "Read: #{name}", 200, entity(name)),
      patch:
        operation(name, "update#{name}", "Update the given fields: #{name}", 200, entity(name))
        |> Map.put(:requestBody, body(ref(name <> "Update"))),
      delete: %{
        tags: [name],
        operationId: "delete#{name}",
        summary: "Delete: #{name}",
        description: deletes(name),
        responses: %{
          "204" => %{description: "Deleted"},
          "default" => %{"$ref": "#/components/responses/Error"}
        }
      }
    }
  end

  @doc """
  What else a delete removes, for the documentation of the API and the MCP tools.
  """
  def deletes("Component"),
    do: "Also deletes its parts. Assets and threats stay; only their links are removed."

  def deletes("Asset"), do: "Threats and components stay; only the links are removed."

  def deletes("Threat"),
    do: "Also deletes its risks. Mitigations stay; only their links are removed."

  def deletes("Risk"), do: "Mitigations stay; only their links are removed."
  def deletes("Mitigation"), do: "The risks stay."

  defp filters("Component") do
    [
      id_filter("parent_id"),
      query("system", %{
        type: "boolean",
        description: "true: only systems, false: only components that are part of another one"
      })
    ]
  end

  defp filters("Asset") do
    [
      linked_filter("component_id"),
      query("classification", %{type: "string", enum: Asset.classifications()}),
      id_filter("owner_member_id")
    ]
  end

  defp filters("Threat"), do: [linked_filter("component_id"), linked_filter("asset_id")]

  defp filters("Risk") do
    [
      id_filter("threat_id"),
      query("status", status(Risk)),
      query("treatment", %{type: "string", enum: Risk.treatments()}),
      id_filter("owner_member_id")
    ]
  end

  defp filters("Mitigation") do
    [
      linked_filter("risk_id"),
      query("status", status(Mitigation)),
      id_filter("owner_member_id")
    ]
  end

  defp filters(_name), do: []

  defp operation(tag, id, summary, status, schema) do
    %{
      tags: [tag],
      operationId: id,
      summary: summary,
      responses: %{
        to_string(status) => %{description: "Success", content: content(schema)},
        "default" => %{"$ref": "#/components/responses/Error"}
      }
    }
  end

  defp schemas() do
    for {name, _path} <- @entities, into: base_schemas() do
      {name, object(Map.merge(read_only_fields(), Map.merge(parents(name), writable(name))))}
    end
    |> Map.merge(
      for {name, _path} <- @entities, into: %{} do
        parent_fields = parents(name)

        {name <> "Create",
         object(Map.merge(parent_fields, writable(name)))
         |> Map.put(:required, ["name", "description" | Map.keys(parent_fields)])}
      end
    )
    |> Map.merge(
      for {name, _path} <- @entities, into: %{} do
        {name <> "Update", object(writable(name))}
      end
    )
  end

  defp base_schemas() do
    %{
      "Organisation" =>
        read_only_fields()
        |> Map.merge(%{
          "name" => %{type: "string"},
          "location" => %{type: ["string", "null"]},
          "attributes" => attributes(names(Organisation.attributes()), ["object", "null"]),
          "risk_scale" => risk_scale(),
          "members" => %{
            type: "array",
            readOnly: true,
            description: "The members. Their ids are the values for owner_member_id.",
            items: object(%{"id" => %{type: "integer"}, "name" => %{type: "string"}})
          }
        })
        |> object(),
      "Error" =>
        object(%{
          "error" =>
            object(%{
              "code" => %{type: "string", examples: ["not_found"]},
              "message" => %{type: "string"},
              "fields" => %{
                type: "object",
                description: "The messages for each field that is not valid",
                additionalProperties: %{type: "array", items: %{type: "string"}}
              }
            })
        })
    }
  end

  defp read_only_fields() do
    %{
      "id" => %{type: "integer", readOnly: true},
      "created_at" => %{type: "string", format: "date-time", readOnly: true},
      "updated_at" => %{type: "string", format: "date-time", readOnly: true}
    }
  end

  # Required to create an entity, and cannot be changed later
  defp parents("Risk"), do: %{"threat_id" => %{type: "integer"}}
  defp parents(_name), do: %{}

  defp writable(name) do
    Map.merge(
      %{
        "key" =>
          optional("string",
            maxLength: Keys.max_length(),
            pattern: "^[A-Za-z][A-Za-z0-9-]*$",
            description:
              "Readable key such as R-01, unique for this kind of entity. It is stored in upper " <>
                "case and cannot be changed once it is set."
          ),
        "name" => %{type: "string", maxLength: 60},
        "description" => %{type: "string", maxLength: 4000}
      },
      fields(name)
    )
  end

  defp fields("Component") do
    stereotypes =
      Enum.map_join(Component.kinds(), "; ", fn kind ->
        "#{kind}: " <> Enum.map_join(Component.stereotypes(kind), ", ", &to_string/1)
      end)

    %{
      "parent_id" =>
        optional("integer",
          description:
            "The component that this one is part of. Without a parent, the component is a " <>
              "system. A change moves the component with its parts; it must not be placed " <>
              "below itself."
        ),
      "kind" => %{type: "string", enum: Component.kinds(), default: "software"},
      "stereotype" =>
        Map.merge(optional("string"), %{
          enum: [nil | Component.kinds() |> Enum.flat_map(&Component.stereotypes/1)],
          description: "Must fit the kind. #{stereotypes}"
        }),
      "attributes" =>
        Map.put(
          attributes(names(Component.attributes())),
          :description,
          "Names and values, only for software. An update replaces all attributes."
        )
    }
  end

  defp fields("Asset") do
    level =
      optional("integer",
        minimum: 1,
        maximum: 5,
        description: "Protection need: 1 very low, 2 low, 3 medium, 4 high, 5 very high"
      )

    date = optional("string", format: "date")

    %{
      "component_ids" => links("components"),
      "confidentiality" => level,
      "integrity" => level,
      "availability" => level,
      "protection_need" => %{
        type: ["integer", "null"],
        readOnly: true,
        description: "The highest of confidentiality, integrity, and availability"
      },
      "classification" => Map.put(optional("string"), :enum, [nil | Asset.classifications()]),
      "owner_member_id" => owner_member(),
      "owner_text" => owner_text(),
      "owner_name" => owner_name(),
      "last_review" => date,
      "next_review" => date
    }
  end

  defp fields("Threat"),
    do: %{"component_ids" => links("components"), "asset_ids" => links("assets")}

  defp fields("Risk") do
    level = fn axis ->
      optional("integer",
        minimum: 1,
        maximum: 5,
        description: "#{axis} on the risk scale of the organisation, see GET /organisation"
      )
    end

    score = fn text ->
      %{type: ["integer", "null"], readOnly: true, description: "#{text}, from 1 to 25"}
    end

    # Owners accept a risk on its page. Clients can only read the acceptance.
    accepted = fn type, format, text ->
      %{type: [type, "null"], readOnly: true, description: text}
      |> then(&if format, do: Map.put(&1, :format, format), else: &1)
    end

    risk_level = fn text ->
      %{
        type: ["string", "null"],
        enum: [nil | RiskScale.risk_levels()],
        readOnly: true,
        description: "The level of the #{text} on the risk scale of the organisation"
      }
    end

    %{
      "status" => status(Risk),
      "treatment" => Map.put(optional("string"), :enum, [nil | Risk.treatments()]),
      "likelihood" => level.("Current likelihood"),
      "impact" => level.("Current impact"),
      "target_likelihood" => level.("Likelihood after the treatment"),
      "target_impact" => level.("Impact after the treatment"),
      "score" => score.("Likelihood × impact"),
      "level" => risk_level.("score"),
      "target_score" => score.("Target likelihood × target impact"),
      "target_level" => risk_level.("target score"),
      "rating_reason" => optional("string", maxLength: 2000),
      "cost_per_event" =>
        optional("integer",
          minimum: 0,
          maximum: 2_147_483_647,
          description: "Estimated cost of one event. It does not change the level."
        ),
      "events_per_year" =>
        optional("number", minimum: 0, description: "Expected events per year"),
      "owner_member_id" => owner_member(),
      "owner_text" => owner_text(),
      "owner_name" => owner_name(),
      "last_review" => optional("string", format: "date"),
      "next_review" => optional("string", format: "date"),
      "accepted_by" => accepted.("string", nil, "The name of the member who accepted the risk"),
      "accepted_at" => accepted.("string", "date-time", "When the risk was accepted"),
      "acceptance_reason" => accepted.("string", nil, "Why the risk was accepted"),
      "accepted_until" => accepted.("string", "date", "The last day of the acceptance")
    }
  end

  defp fields("Mitigation") do
    text = optional("string", maxLength: 255)
    date = optional("string", format: "date")

    %{
      "risk_ids" => links("risks"),
      "status" => status(Mitigation),
      "due_date" => date,
      "owner_member_id" => owner_member(),
      "owner_text" => owner_text(),
      "owner_name" => owner_name(),
      "issue_link" => text,
      "implementation_date" => date,
      "implementation_notes" => text,
      "verification_date" => date,
      "verification_method" => text,
      "verification_result" => text
    }
  end

  defp risk_scale() do
    level =
      object(%{"name" => %{type: "string"}, "description" => %{type: ["string", "null"]}})

    levels = %{type: "array", items: level, minItems: 5, maxItems: 5}

    object(%{
      "likelihood" => levels,
      "impact" => levels,
      "medium_from" => %{type: "integer", description: "The lowest score of the level medium"},
      "high_from" => %{type: "integer", description: "The lowest score of the level high"},
      "accept_up_to" => %{
        type: "string",
        enum: RiskScale.risk_levels(),
        description: "The highest risk level that may be accepted"
      }
    })
    |> Map.merge(%{
      readOnly: true,
      description:
        "The scale on which the organisation rates its risks. The levels have the numbers 1 to 5. " <>
          "Owners change it on the page Risk scale."
    })
  end

  defp owner_member() do
    optional("integer",
      description:
        "The owner, a member of the organisation: an id from the members of " <>
          "GET /organisation. Cannot be set together with owner_text."
    )
  end

  defp owner_text() do
    optional("string",
      maxLength: 100,
      description: "The owner as a text, for example a role, if it is not a member."
    )
  end

  defp owner_name() do
    %{
      type: ["string", "null"],
      readOnly: true,
      description: "The name of the member, or owner_text. Null if there is no owner."
    }
  end

  defp links(kind) do
    %{
      type: "array",
      items: %{type: "integer"},
      uniqueItems: true,
      description: "The ids of the linked #{kind}. An update replaces all links."
    }
  end

  defp attributes(names, type \\ "object") do
    %{
      type: type,
      description: "Names and values. An update replaces all attributes.",
      properties: Map.new(names, fn name -> {name, %{type: "string", maxLength: 500}} end)
    }
  end

  defp names(attributes), do: Enum.map(attributes, & &1.name)

  defp status(schema), do: %{type: "string", enum: Ecto.Enum.values(schema, :status)}
  defp optional(type, opts \\ []), do: Map.merge(%{type: [type, "null"]}, Map.new(opts))

  defp id_filter(name), do: query(name, %{type: "integer"})

  defp linked_filter(name),
    do: query(name, %{type: "integer", description: "Only entities that are linked to it"})

  defp query(name, schema), do: %{name: name, in: "query", required: false, schema: schema}

  defp entity(name), do: object(%{"data" => ref(name)})

  defp page(name) do
    object(%{
      "data" => %{type: "array", items: ref(name)},
      "page" => %{type: "integer"},
      "page_size" => %{type: "integer"},
      "total" => %{type: "integer", description: "Number of entities on all pages"}
    })
  end

  defp object(properties), do: %{type: "object", properties: properties}
  defp body(schema), do: %{required: true, content: content(schema)}
  defp content(schema), do: %{"application/json" => %{schema: schema}}
  defp ref(name), do: %{"$ref": "#/components/schemas/#{name}"}
end
