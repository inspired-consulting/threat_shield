defmodule ThreatShieldWeb.McpTest do
  use ThreatShieldWeb.ConnCase

  import ThreatShield.AccountsFixtures
  import ThreatShield.ApiTokensFixtures
  import ThreatShield.AssetsFixtures
  import ThreatShield.MembersFixtures
  import ThreatShield.OrganisationsFixtures
  import ThreatShield.ThreatsFixtures

  @version "2026-07-28"
  @reading_tools ["get_organisation", "list_entities", "get_entity"]

  setup do
    user = user_fixture()
    organisation = organisation_fixture(user, %{name: "ACME"})
    secret = api_token_fixture(user, organisation)
    %{user: user, organisation: organisation, secret: secret}
  end

  defp post_mcp(secret, body, headers) do
    [
      {"authorization", "Bearer #{secret}"},
      {"content-type", "application/json"},
      {"accept", "application/json, text/event-stream"}
      | headers
    ]
    |> Enum.reduce(build_conn(), fn {name, value}, conn -> put_req_header(conn, name, value) end)
    |> post("/api/mcp", Jason.encode!(body))
  end

  defp message(method, params), do: %{jsonrpc: "2.0", id: 1, method: method, params: params}

  # a request of a client with the current protocol version
  defp modern(secret, method, params \\ %{}, changed_headers \\ []) do
    meta = %{
      "io.modelcontextprotocol/protocolVersion" => @version,
      "io.modelcontextprotocol/clientCapabilities" => %{}
    }

    headers =
      %{"mcp-protocol-version" => @version, "mcp-method" => method, "mcp-name" => params[:name]}
      |> Map.merge(Map.new(changed_headers))
      |> Enum.reject(fn {_, value} -> is_nil(value) end)

    post_mcp(secret, message(method, Map.put_new(params, :_meta, meta)), headers)
  end

  defp tool_names(secret) do
    response = json_response(modern(secret, "tools/list"), 200)
    Enum.map(response["result"]["tools"], & &1["name"])
  end

  # Returns the decoded data of a tool, or the error text.
  defp call(secret, name, arguments) do
    conn = modern(secret, "tools/call", %{name: name, arguments: arguments})
    result = json_response(conn, 200)["result"]
    assert %{"content" => [%{"type" => "text", "text" => text}], "isError" => error?} = result
    if error?, do: {:error, text}, else: {:ok, Jason.decode!(text)}
  end

  describe "access" do
    test "needs a valid token" do
      assert json_response(modern("wrong", "tools/list"), 401)
    end

    test "is refused for other origins", %{secret: secret} do
      assert json_response(modern(secret, "tools/list", %{}, [{"origin", "https://x.com"}]), 403)

      own = [{"origin", ThreatShieldWeb.Endpoint.url()}]
      assert json_response(modern(secret, "tools/list", %{}, own), 200)
    end

    test "allows only POST" do
      for method <- [:get, :delete] do
        conn = build_conn() |> put_req_header("accept", "text/event-stream")
        conn = dispatch(conn, @endpoint, method, "/api/mcp", nil)
        assert json_response(conn, 405)
        assert get_resp_header(conn, "allow") == ["POST"]
      end
    end
  end

  describe "a modern client" do
    test "discovers the server", %{secret: secret} do
      response = json_response(modern(secret, "server/discover"), 200)
      assert %{"jsonrpc" => "2.0", "id" => 1, "result" => result} = response

      assert %{
               "resultType" => "complete",
               "supportedVersions" => [@version],
               "capabilities" => %{"tools" => %{}},
               "ttlMs" => _,
               "cacheScope" => "private",
               "_meta" => %{
                 "io.modelcontextprotocol/serverInfo" => %{"name" => "ThreatShield"}
               }
             } = result
    end

    test "gets an error for an unsupported version", %{secret: secret} do
      meta = %{
        "io.modelcontextprotocol/protocolVersion" => "2030-01-01",
        "io.modelcontextprotocol/clientCapabilities" => %{}
      }

      headers = [{"mcp-protocol-version", "2030-01-01"}]
      error = json_response(modern(secret, "tools/list", %{_meta: meta}, headers), 400)["error"]

      assert %{"code" => -32_022, "data" => data} = error
      assert data == %{"supported" => [@version], "requested" => "2030-01-01"}
    end

    test "gets an error for wrong metadata", %{secret: secret} do
      code = fn conn, status -> json_response(conn, status)["error"]["code"] end
      tool = %{name: "get_organisation"}

      assert code.(modern(secret, "tools/list", %{_meta: %{}}), 400) == -32_602

      for header <- ["mcp-protocol-version", "mcp-method", "mcp-name"], value <- [nil, "other"] do
        assert code.(modern(secret, "tools/call", tool, [{header, value}]), 400) == -32_020
      end

      encoded = "=?base64?#{Base.encode64("get_organisation")}?="
      assert json_response(modern(secret, "tools/call", tool, [{"mcp-name", encoded}]), 200)

      assert code.(modern(secret, "unknown/method"), 404) == -32_601
      assert code.(modern(secret, "ping"), 404) == -32_601
      assert code.(modern(secret, "tools/call", %{name: "unknown"}), 200) == -32_602

      conn = modern(secret, "tools/call", %{name: "get_organisation", arguments: [1]})
      assert code.(conn, 200) == -32_602
    end
  end

  describe "a legacy client" do
    test "initializes and uses the tools", %{secret: secret} do
      params = %{protocolVersion: "2025-06-18", capabilities: %{}, clientInfo: %{name: "x"}}
      result = json_response(post_mcp(secret, message("initialize", params), []), 200)["result"]

      assert %{
               "protocolVersion" => "2025-06-18",
               "capabilities" => %{"tools" => _},
               "serverInfo" => %{"name" => "ThreatShield"}
             } = result

      headers = [{"mcp-protocol-version", "2025-06-18"}]
      notification = %{jsonrpc: "2.0", method: "notifications/initialized"}
      assert response(post_mcp(secret, notification, headers), 202) == ""

      assert %{"result" => %{}} =
               json_response(post_mcp(secret, message("ping", %{}), headers), 200)

      for headers <- [headers, []] do
        result = json_response(post_mcp(secret, message("tools/list", %{}), headers), 200)
        assert length(result["result"]["tools"]) == 18
      end

      params = %{name: "get_organisation"}
      result = json_response(post_mcp(secret, message("tools/call", params), headers), 200)
      assert [%{"text" => text}] = result["result"]["content"]
      assert text =~ "ACME"

      conn = post_mcp(secret, message("unknown/method", %{}), headers)
      assert json_response(conn, 200)["error"]["code"] == -32_601
    end

    test "gets the newest legacy version if it asks for an unknown one", %{secret: secret} do
      conn = post_mcp(secret, message("initialize", %{protocolVersion: "2024-11-05"}), [])
      assert json_response(conn, 200)["result"]["protocolVersion"] == "2025-11-25"
    end
  end

  test "refuses messages that are no JSON-RPC requests", %{secret: secret} do
    for body <- [%{}, %{jsonrpc: "2.0", id: nil, method: "ping"}, %{id: 1, method: "ping"}, [1]] do
      assert json_response(post_mcp(secret, body, []), 400)["error"]
    end

    conn = post_mcp(secret, message("tools/list", [1]), [])
    assert json_response(conn, 400)["error"]["code"] == -32_602
  end

  describe "tools" do
    test "have complete definitions", %{secret: secret} do
      tools = json_response(modern(secret, "tools/list"), 200)["result"]["tools"]
      assert length(tools) == 18

      filters = Enum.find(tools, &(&1["name"] == "list_entities"))["inputSchema"]["properties"]
      assert filters["component_id"]["description"] == "Filter, only for: asset, threat"
      assert filters["status"]["description"] =~ "risk (identified, assessed"

      for tool <- tools do
        assert %{"description" => _, "inputSchema" => %{"type" => "object"} = schema} = tool
        refute inspect(schema) =~ "readOnly"
        for name <- schema["required"] || [], do: assert(schema["properties"][name])
      end
    end

    test "depend on the token and the role", context do
      %{user: user, organisation: organisation, secret: secret} = context
      viewer = user_fixture()
      membership_fixture(organisation, viewer, :viewer)

      assert Enum.take(tool_names(secret), 3) == @reading_tools
      assert "update_mitigation" in tool_names(secret)
      assert "delete_mitigation" in tool_names(secret)

      for {secret, message} <- [
            {api_token_fixture(viewer, organisation), "Your role does not allow"},
            {api_token_fixture(user, organisation, %{read_only: true}), "token is read-only"}
          ] do
        assert tool_names(secret) == @reading_tools
        assert {:ok, %{"name" => "ACME"}} = call(secret, "get_organisation", %{})

        arguments = %{name: "New", description: "Text"}
        assert {:error, text} = call(secret, "create_asset", arguments)
        assert text =~ message
        assert {:ok, %{"total" => 0}} = call(secret, "list_entities", %{kind: "asset"})
      end
    end

    test "create, update, list, and read all kinds of entities", %{secret: secret} do
      # {kind, field to create it, filter to find it, the kind of the other entity}
      for {kind, field, filter, parent} <- [
            {"component", nil, nil, nil},
            {"asset", "component_ids", "component_id", "component"},
            {"threat", "asset_ids", "asset_id", "asset"},
            {"risk", "threat_id", "threat_id", "threat"},
            {"mitigation", "risk_ids", "risk_id", "risk"}
          ],
          reduce: %{} do
        ids ->
          link = if field && field =~ "_ids", do: [ids[parent]], else: ids[parent]
          create = if parent, do: %{field => link}, else: %{}
          reference = if parent, do: %{filter => ids[parent]}, else: %{}
          arguments = Map.merge(%{"name" => "New", "description" => "Text"}, create)

          assert {:ok, %{"id" => id}} = call(secret, "create_#{kind}", arguments)

          assert {:ok, %{"name" => "Changed", "description" => "Text"} = entity} =
                   call(secret, "update_#{kind}", %{id: id, name: "Changed"})

          assert {:ok, ^entity} = call(secret, "get_entity", %{kind: kind, id: id})

          assert {:ok, %{"data" => [^entity], "total" => 1}} =
                   call(secret, "list_entities", Map.put(reference, "kind", kind))

          Map.put(ids, kind, id)
      end
    end

    test "delete entities of the organisation", %{user: user, organisation: organisation} = c do
      asset = asset_fixture(user, organisation, %{key: "A-7"})
      threat = threat_fixture(user, organisation, %{asset_ids: [asset.id]})
      other = organisation_fixture(user)
      foreign = asset_fixture(user, other)

      assert {:error, text} = call(c.secret, "delete_asset", %{id: foreign.id})
      assert text =~ "does not exist"
      assert ThreatShield.Repo.get!(ThreatShield.Assets.Asset, foreign.id)

      assert {:ok, %{"deleted" => deleted}} = call(c.secret, "delete_asset", %{id: asset.id})

      assert deleted == %{
               "kind" => "asset",
               "id" => asset.id,
               "key" => "A-7",
               "name" => asset.name
             }

      assert {:error, _} = call(c.secret, "delete_asset", %{id: asset.id})

      assert {:ok, %{"asset_ids" => []}} =
               call(c.secret, "get_entity", %{kind: "threat", id: threat.id})

      viewer = user_fixture()
      membership_fixture(organisation, viewer, :viewer)
      secret = api_token_fixture(viewer, organisation)
      assert {:error, text} = call(secret, "delete_threat", %{id: threat.id})
      assert text =~ "Your role does not allow"
      assert {:ok, _} = call(c.secret, "delete_threat", %{id: threat.id})
    end

    test "do not reach another organisation of the user", %{user: user, secret: secret} do
      other = organisation_fixture(user)
      asset = asset_fixture(user, other)
      threat = threat_fixture(user, other)

      assert {:ok, %{"total" => 0}} = call(secret, "list_entities", %{kind: "asset"})

      for {tool, arguments} <- [
            {"get_entity", %{kind: "asset", id: asset.id}},
            {"update_asset", %{id: asset.id, name: "Changed"}},
            {"create_risk", %{threat_id: threat.id, name: "New", description: "Text"}},
            {"create_threat", %{asset_ids: [asset.id], name: "New", description: "Text"}}
          ] do
        assert {:error, text} = call(secret, tool, arguments)
        assert text =~ "does not exist" or text =~ "must be ids of this organisation"
      end
    end

    test "set keys and filter by them", %{secret: secret} do
      arguments = %{name: "New", description: "Text", key: "a-9"}
      assert {:ok, %{"key" => "A-9", "id" => id}} = call(secret, "create_asset", arguments)

      assert {:ok, %{"data" => [%{"id" => ^id}]}} =
               call(secret, "list_entities", %{kind: "asset", key: "A-9"})

      assert {:error, "The value of key is not valid."} =
               call(secret, "list_entities", %{kind: "asset", key: 9})

      assert {:error, text} = call(secret, "update_asset", %{id: id, key: "A-10"})
      assert text =~ "cannot be changed"
    end

    test "build the component tree", %{secret: secret} do
      assert {:ok, %{"id" => system}} =
               call(secret, "create_component", %{name: "Shop", description: "D"})

      arguments = %{
        name: "Server",
        description: "D",
        parent_id: system,
        kind: "hardware",
        stereotype: "server"
      }

      assert {:ok, %{"id" => part, "parent_id" => ^system}} =
               call(secret, "create_component", arguments)

      assert {:ok, %{"data" => [%{"id" => ^system}]}} =
               call(secret, "list_entities", %{kind: "component", system: true})

      assert {:ok, %{"data" => [%{"id" => ^part}]}} =
               call(secret, "list_entities", %{kind: "component", parent_id: system})

      assert {:error, text} = call(secret, "update_component", %{id: system, parent_id: part})
      assert text =~ "cannot be the component or one of its parts"
    end

    test "explain wrong arguments", %{secret: secret} do
      for {tool, arguments, expected} <- [
            {"list_entities", %{}, "Missing arguments: kind"},
            {"list_entities", %{kind: "user"}, "The kind must be one of: component, asset"},
            {"list_entities", %{kind: "component", asset_id: 1}, "Unknown parameter: asset_id"},
            {"list_entities", %{kind: "risk", status: "x"}, "The value of status is not valid"},
            {"list_entities", %{kind: "asset", page_size: 500}, "page_size must be a number"},
            {"create_asset", %{name: "New"}, "Missing arguments: description"},
            {"create_asset", %{name: "New", description: "Text", titel: "x"},
             "Unknown arguments: titel"},
            {"create_asset", %{name: "New", description: "Text", confidentiality: 9},
             "confidentiality"},
            {"update_asset", %{name: "New"}, "Missing arguments: id"},
            {"get_entity", %{kind: "asset", id: "x"}, "does not exist"}
          ] do
        assert {:error, text} = call(secret, tool, arguments)
        assert text =~ expected
      end

      assert {:ok, _} = call(secret, "list_entities", %{kind: "asset", component_id: nil})
    end
  end
end
