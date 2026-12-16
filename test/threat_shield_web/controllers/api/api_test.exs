defmodule ThreatShieldWeb.ApiTest do
  @moduledoc """
  Tests the REST API. Most tests run for all five kinds of entities.
  """
  use ThreatShieldWeb.ConnCase

  import ThreatShield.AccountsFixtures
  import ThreatShield.ApiTokensFixtures
  import ThreatShield.AssetsFixtures
  import ThreatShield.MembersFixtures
  import ThreatShield.MitigationsFixtures
  import ThreatShield.OrganisationsFixtures
  import ThreatShield.RisksFixtures
  import ThreatShield.ThreatsFixtures

  alias ThreatShield.Accounts.Membership
  alias ThreatShield.Repo
  alias ThreatShield.Components
  alias ThreatShieldWeb.Api.OpenApi

  @kinds ~w(components assets threats risks mitigations)

  # `user` is a member of both organisations, the token is for the first one.
  setup do
    user = user_fixture()
    organisation = organisation_fixture(user, %{name: "ACME"})

    %{
      user: user,
      organisation: organisation,
      ids: entities(user, organisation),
      foreign_ids: entities(user, organisation_fixture(user)),
      secret: api_token_fixture(user, organisation)
    }
  end

  defp entities(user, organisation) do
    {:ok, component} =
      Components.create_component(user, organisation, %{name: "S", description: "D"})

    asset = asset_fixture(user, organisation, %{component_ids: [component.id]})

    threat =
      threat_fixture(user, organisation, %{component_ids: [component.id], asset_ids: [asset.id]})

    risk = risk_fixture(user, threat.id)
    mitigation = mitigation_fixture(user, risk)

    %{
      "components" => component.id,
      "assets" => asset.id,
      "threats" => threat.id,
      "risks" => risk.id,
      "mitigations" => mitigation.id
    }
  end

  defp request(secret, method, path, body \\ nil) do
    conn =
      build_conn()
      |> put_req_header("authorization", "Bearer #{secret}")
      |> put_req_header("content-type", "application/json")

    dispatch(conn, @endpoint, method, "/api/v1" <> path, body && Jason.encode!(body))
  end

  defp scale_params(limits) do
    level = fn i -> %{"name" => "Level #{i}", "description" => "Text #{i}"} end
    levels = Map.new(0..4, &{to_string(&1), level.(&1 + 1)})

    %{
      "likelihood" => levels,
      "impact" => levels,
      "medium_from" => limits[:medium_from],
      "high_from" => limits[:high_from]
    }
  end

  defp schema("components"), do: ThreatShield.Components.Component
  defp schema("assets"), do: ThreatShield.Assets.Asset
  defp schema("threats"), do: ThreatShield.Threats.Threat
  defp schema("risks"), do: ThreatShield.Risks.Risk
  defp schema("mitigations"), do: ThreatShield.Mitigations.Mitigation

  defp parent("risks", ids), do: %{threat_id: ids["threats"]}
  defp parent(_kind, _ids), do: %{}

  defp error(conn, status), do: json_response(conn, status)["error"]

  defp field_names(map), do: map |> Enum.map(fn {name, _} -> name end) |> Enum.sort()

  describe "authentication" do
    test "is required", %{secret: secret} do
      for header <- [nil, "Bearer wrong", "Basic #{secret}", secret, "Bearer "] do
        conn = build_conn()
        conn = if header, do: put_req_header(conn, "authorization", header), else: conn
        conn = get(conn, "/api/v1/assets")

        assert %{"code" => "unauthorized"} = error(conn, 401)
        assert get_resp_header(conn, "www-authenticate") == ["Bearer"]
      end
    end

    test "does not accept the session of the browser", %{user: user} do
      assert build_conn() |> log_in_user(user) |> get("/api/v1/assets") |> error(401)
    end

    test "limits the requests", %{secret: secret} do
      limit = Application.fetch_env!(:threat_shield, :api_requests_per_minute)
      Application.put_env(:threat_shield, :api_requests_per_minute, 2)
      on_exit(fn -> Application.put_env(:threat_shield, :api_requests_per_minute, limit) end)

      results = for _ <- 1..5, do: request(secret, :get, "/organisation")
      assert List.first(results).status == 200

      # five requests can touch two periods of one minute, so at least one is refused
      refused = Enum.find(results, &(&1.status == 429))
      assert %{"code" => "too_many_requests"} = error(refused, 429)
      assert get_resp_header(refused, "retry-after") == ["60"]
    end
  end

  describe "reading" do
    test "the organisation of the token", %{secret: secret, organisation: organisation} do
      data = json_response(request(secret, :get, "/organisation"), 200)["data"]
      assert data["id"] == organisation.id
      assert data["name"] == "ACME"
    end

    for kind <- @kinds do
      test "#{kind}: only of the organisation of the token", %{
        secret: secret,
        ids: ids,
        foreign_ids: foreign_ids
      } do
        id = ids[unquote(kind)]

        response = json_response(request(secret, :get, "/#{unquote(kind)}"), 200)
        assert %{"page" => 1, "page_size" => 50, "total" => 1} = response
        assert [%{"id" => ^id} = data] = response["data"]

        assert json_response(request(secret, :get, "/#{unquote(kind)}/#{id}"), 200)["data"] ==
                 data

        for other <- [foreign_ids[unquote(kind)], 0, -1, "abc", "1a", 99_999_999_999_999_999_999] do
          conn = request(secret, :get, "/#{unquote(kind)}/#{other}")
          assert %{"code" => "not_found"} = error(conn, 404)
        end
      end
    end

    test "pages", %{secret: secret, user: user, organisation: organisation, ids: ids} do
      %{id: second} = asset_fixture(user, organisation)
      %{id: third} = asset_fixture(user, organisation)

      page = fn query ->
        response = json_response(request(secret, :get, "/assets?" <> query), 200)
        assert response["total"] == 3
        Enum.map(response["data"], & &1["id"])
      end

      assert page.("page_size=2") == [ids["assets"], second]
      assert page.("page_size=2&page=2") == [third]
      assert page.("page_size=2&page=3") == []
    end

    test "filters", %{
      secret: secret,
      user: user,
      organisation: organisation,
      ids: ids,
      foreign_ids: foreign_ids
    } do
      asset_fixture(user, organisation)
      risk_fixture(user, ids["threats"], %{status: :assessed, treatment: :accept})

      total = fn path -> json_response(request(secret, :get, path), 200)["total"] end

      assert total.("/assets") == 2
      assert total.("/assets?component_id=#{ids["components"]}") == 1
      assert total.("/assets?component_id=#{foreign_ids["components"]}") == 0
      assert total.("/threats?asset_id=#{ids["assets"]}&component_id=#{ids["components"]}") == 1
      assert total.("/risks?status=assessed&treatment=accept&threat_id=#{ids["threats"]}") == 1
      assert total.("/risks?treatment=reduce") == 0
      assert total.("/mitigations?risk_id=#{ids["risks"]}&status=open") == 1
    end

    test "refuses wrong parameters", %{secret: secret} do
      for path <- [
            "/assets?page=0",
            "/assets?page_size=101",
            "/assets?page[]=1",
            "/assets?component_id=x",
            "/assets?componentid=1",
            "/risks?status=unknown"
          ] do
        assert %{"code" => "bad_request"} = error(request(secret, :get, path), 400)
      end
    end
  end

  describe "writing" do
    for kind <- @kinds do
      test "#{kind}: creates and updates", %{secret: secret, ids: ids} do
        path = "/#{unquote(kind)}"
        body = Map.merge(%{name: "New", description: "Text"}, parent(unquote(kind), ids))

        data = json_response(request(secret, :post, path, body), 201)["data"]
        assert %{"name" => "New", "description" => "Text", "id" => id} = data

        data = json_response(request(secret, :patch, "#{path}/#{id}", %{name: "Changed"}), 200)
        assert %{"name" => "Changed", "description" => "Text", "id" => ^id} = data["data"]
        assert json_response(request(secret, :get, "#{path}/#{id}"), 200) == data
      end

      test "#{kind}: refuses invalid data", %{secret: secret, ids: ids} do
        path = "/#{unquote(kind)}"
        body = Map.merge(%{name: String.duplicate("x", 61)}, parent(unquote(kind), ids))

        error = error(request(secret, :post, path, body), 422)
        assert error["code"] == "unprocessable_entity"

        assert error["fields"] == %{
                 "name" => ["should be at most 60 character(s)"],
                 "description" => ["can't be blank"]
               }

        conn = request(secret, :patch, "#{path}/#{ids[unquote(kind)]}", %{name: nil})
        assert error(conn, 422)["fields"] == %{"name" => ["can't be blank"]}
      end

      test "#{kind}: cannot change another organisation", %{
        secret: secret,
        foreign_ids: foreign_ids
      } do
        path = "/#{unquote(kind)}/#{foreign_ids[unquote(kind)]}"
        assert error(request(secret, :patch, path, %{name: "Changed"}), 404)
      end

      test "#{kind}: a viewer and a read-only token can only read", %{
        user: user,
        organisation: organisation,
        ids: ids
      } do
        viewer = user_fixture()
        membership_fixture(organisation, viewer, :viewer)
        path = "/#{unquote(kind)}"
        body = Map.merge(%{name: "New", description: "Text"}, parent(unquote(kind), ids))

        for secret <- [
              api_token_fixture(viewer, organisation),
              api_token_fixture(user, organisation, %{read_only: true})
            ] do
          assert json_response(request(secret, :get, path), 200)["total"] == 1
          assert %{"code" => "forbidden"} = error(request(secret, :post, path, body), 403)

          conn = request(secret, :patch, "#{path}/#{ids[unquote(kind)]}", %{name: "Changed"})
          assert %{"code" => "forbidden"} = error(conn, 403)

          conn = request(secret, :delete, "#{path}/#{ids[unquote(kind)]}")
          assert %{"code" => "forbidden"} = error(conn, 403)
        end

        assert json_response(request(api_token_fixture(user, organisation), :get, path), 200)[
                 "total"
               ] == 1
      end

      test "#{kind}: deletes", %{secret: secret, ids: ids, foreign_ids: foreign_ids} do
        path = "/#{unquote(kind)}"

        # The user is a member of the other organisation, but the token is not.
        foreign = "#{path}/#{foreign_ids[unquote(kind)]}"
        assert error(request(secret, :delete, foreign), 404)
        assert Repo.get!(schema(unquote(kind)), foreign_ids[unquote(kind)])

        own = "#{path}/#{ids[unquote(kind)]}"
        conn = request(secret, :delete, own)
        assert response(conn, 204) == ""
        assert error(request(secret, :get, own), 404)
        assert error(request(secret, :delete, own), 404)
        assert error(request(secret, :delete, "#{path}/x"), 404)
      end
    end

    test "a delete removes the dependent entities and the links", %{secret: secret, ids: ids} do
      count = fn kind -> json_response(request(secret, :get, "/#{kind}"), 200)["total"] end

      # The threat takes its risk with it; the mitigation stays without a link.
      assert response(request(secret, :delete, "/threats/#{ids["threats"]}"), 204)
      assert count.("risks") == 0
      mitigation = "/mitigations/#{ids["mitigations"]}"
      assert json_response(request(secret, :get, mitigation), 200)["data"]["risk_ids"] == []

      # The component takes its parts with it; the asset stays without a link.
      body = %{name: "Part", description: "D", parent_id: ids["components"]}
      assert json_response(request(secret, :post, "/components", body), 201)
      assert response(request(secret, :delete, "/components/#{ids["components"]}"), 204)
      assert count.("components") == 0
      asset = "/assets/#{ids["assets"]}"
      assert json_response(request(secret, :get, asset), 200)["data"]["component_ids"] == []
    end

    test "references must belong to the organisation", %{
      secret: secret,
      ids: ids,
      foreign_ids: foreign_ids
    } do
      for {kind, field, target} <- [
            {"assets", "component_ids", "components"},
            {"threats", "component_ids", "components"},
            {"threats", "asset_ids", "assets"},
            {"mitigations", "risk_ids", "risks"}
          ],
          id <- [foreign_ids[target], "x", 99_999_999_999_999_999_999, %{}],
          value <- [[ids[target], id], id] do
        body = %{"name" => "New", "description" => "Text", field => value}
        expected = %{field => ["must be ids of this organisation"]}

        assert error(request(secret, :post, "/#{kind}", body), 422)["fields"] == expected
        conn = request(secret, :patch, "/#{kind}/#{ids[kind]}", %{field => value})
        assert error(conn, 422)["fields"] == expected
      end

      for {kind, field, target} <- [{"risks", "threat_id", "threats"}],
          id <- [foreign_ids[target], "x", 99_999_999_999_999_999_999, %{}] do
        body = %{"name" => "New", "description" => "Text", field => id}
        expected = %{field => ["does not exist in this organisation"]}

        assert error(request(secret, :post, "/#{kind}", body), 422)["fields"] == expected
      end

      assert error(request(secret, :post, "/risks", %{name: "N", description: "T"}), 422)
    end

    test "fields that a client may not set are ignored", %{
      secret: secret,
      ids: ids,
      foreign_ids: foreign_ids
    } do
      body = %{id: 1, organisation_id: 1, threat_id: foreign_ids["threats"], impact: 2, score: 9}
      data = json_response(request(secret, :patch, "/risks/#{ids["risks"]}", body), 200)["data"]

      assert data["id"] == ids["risks"]
      assert data["threat_id"] == ids["threats"]
      assert data["impact"] == 2
      assert data["score"] == nil
    end

    test "a list of links replaces the links",
         %{secret: secret, ids: ids, user: user, organisation: organisation} do
      path = "/threats/#{ids["threats"]}"

      assert %{"asset_ids" => [_], "component_ids" => [_]} =
               json_response(request(secret, :get, path), 200)["data"]

      conn = request(secret, :patch, path, %{asset_ids: []})

      assert %{"asset_ids" => [], "component_ids" => component_ids} =
               json_response(conn, 200)["data"]

      assert component_ids == [ids["components"]]

      {:ok, other} =
        Components.create_component(user, organisation, %{name: "O", description: "D"})

      conn =
        request(secret, :patch, path, %{component_ids: [other.id, ids["components"], other.id]})

      assert json_response(conn, 200)["data"]["component_ids"] ==
               Enum.sort([other.id, ids["components"]])

      conn = request(secret, :post, "/threats", %{name: "N", description: "D"})
      assert %{"asset_ids" => [], "component_ids" => []} = json_response(conn, 201)["data"]
    end

    test "protection need, classification, owner, and reviews of an asset",
         %{secret: secret, ids: ids, user: user, organisation: organisation} do
      member = Repo.get_by!(Membership, user_id: user.id, organisation_id: organisation.id)

      members = json_response(request(secret, :get, "/organisation"), 200)["data"]["members"]
      assert members == [%{"id" => member.id, "name" => user.email}]

      path = "/assets/#{ids["assets"]}"

      body = %{
        confidentiality: 4,
        availability: 2,
        classification: "confidential",
        owner_member_id: member.id,
        next_review: "2027-02-01"
      }

      data = json_response(request(secret, :patch, path, body), 200)["data"]

      assert %{
               "confidentiality" => 4,
               "integrity" => nil,
               "availability" => 2,
               "protection_need" => 4,
               "classification" => "confidential",
               "owner_member_id" => member_id,
               "owner_text" => nil,
               "owner_name" => owner_name,
               "next_review" => "2027-02-01"
             } = data

      assert member_id == member.id
      assert owner_name == user.email

      total = fn query ->
        json_response(request(secret, :get, "/assets?" <> query), 200)["total"]
      end

      assert total.("classification=confidential&owner_member_id=#{member.id}") == 1
      assert total.("classification=public") == 0
      assert error(request(secret, :get, "/assets?classification=secret"), 400)

      # read-only fields are ignored
      conn = request(secret, :patch, path, %{protection_need: 1, owner_name: "x"})

      assert %{"protection_need" => 4, "owner_name" => ^owner_name} =
               json_response(conn, 200)["data"]

      conn = request(secret, :patch, path, %{owner_text: "Sales"})

      assert error(conn, 422)["fields"] == %{
               "owner_text" => ["choose a member or enter a text, not both"]
             }

      conn = request(secret, :patch, path, %{owner_member_id: nil, owner_text: "Sales"})

      assert %{"owner_member_id" => nil, "owner_name" => "Sales"} =
               json_response(conn, 200)["data"]
    end

    test "the owner of an asset or a risk must be a member of the organisation",
         %{secret: secret, ids: ids} do
      other = organisation_fixture(user_fixture())
      stranger = Repo.get_by!(Membership, organisation_id: other.id)

      for kind <- ~w(assets risks), id <- [stranger.id, "x", 99_999_999_999_999_999_999] do
        conn = request(secret, :patch, "/#{kind}/#{ids[kind]}", %{owner_member_id: id})
        assert error(conn, 422)["fields"] == %{"owner_member_id" => ["is not a member"]}
      end
    end

    test "rating of a risk on the scale of the organisation",
         %{secret: secret, ids: ids, user: user, organisation: organisation} do
      scale = json_response(request(secret, :get, "/organisation"), 200)["data"]["risk_scale"]
      assert %{"medium_from" => 5, "high_from" => 10} = scale
      assert [%{"name" => "Rare"} | _] = scale["likelihood"]
      assert length(scale["impact"]) == 5

      path = "/risks/#{ids["risks"]}"

      body = %{
        likelihood: 3,
        impact: 4,
        target_likelihood: 2,
        target_impact: 2,
        treatment: "reduce",
        status: "in_treatment",
        rating_reason: "Often seen",
        next_review: "2027-01-31"
      }

      data = json_response(request(secret, :patch, path, body), 200)["data"]

      assert %{
               "score" => 12,
               "level" => "high",
               "target_score" => 4,
               "target_level" => "low",
               "treatment" => "reduce",
               "status" => "in_treatment",
               "owner_name" => nil
             } = data

      # The organisation changes its limits; the rating stays, the level changes.
      {:ok, _} =
        ThreatShield.Organisations.update_risk_scale(user, organisation.id, %{
          "risk_scale" => scale_params(medium_from: 4, high_from: 13)
        })

      data = json_response(request(secret, :get, path), 200)["data"]
      assert %{"score" => 12, "level" => "medium", "target_level" => "medium"} = data

      for {field, value} <- [likelihood: 6, impact: 0, treatment: "ignore", status: "accepted"] do
        conn = request(secret, :patch, path, %{field => value})
        assert error(conn, 422)["fields"] == %{to_string(field) => ["is invalid"]}
      end

      body = Map.merge(body, %{threat_id: ids["threats"], name: "N", description: "D"})

      assert json_response(request(secret, :post, "/risks", body), 201)["data"]["level"] ==
               "medium"
    end

    test "a mitigation with several risks, a due date, and an owner",
         %{secret: secret, ids: ids, user: user, organisation: organisation} do
      member = Repo.get_by!(Membership, user_id: user.id, organisation_id: organisation.id)
      second = risk_fixture(user, ids["threats"])

      body = %{
        name: "Backup",
        description: "Daily",
        risk_ids: [second.id, ids["risks"]],
        due_date: "2027-02-28",
        owner_member_id: member.id
      }

      data = json_response(request(secret, :post, "/mitigations", body), 201)["data"]

      assert %{"due_date" => "2027-02-28", "owner_name" => owner_name, "risk_ids" => risk_ids} =
               data

      assert owner_name == user.email
      assert risk_ids == Enum.sort([second.id, ids["risks"]])
      refute Map.has_key?(data, "is_implemented")

      total = fn query ->
        json_response(request(secret, :get, "/mitigations?" <> query), 200)["total"]
      end

      assert total.("risk_id=#{second.id}") == 1
      assert total.("risk_id=#{ids["risks"]}") == 2
      assert total.("owner_member_id=#{member.id}") == 1

      conn = request(secret, :patch, "/mitigations/#{data["id"]}", %{risk_ids: []})
      assert json_response(conn, 200)["data"]["risk_ids"] == []
      assert total.("risk_id=#{second.id}") == 0

      conn = request(secret, :post, "/mitigations", %{name: "Policy", description: "D"})
      assert json_response(conn, 201)["data"]["risk_ids"] == []
    end

    test "attributes of a component", %{secret: secret, ids: ids} do
      path = "/components/#{ids["components"]}"

      conn = request(secret, :patch, path, %{attributes: %{"Database" => "MySQL"}})
      assert json_response(conn, 200)["data"]["attributes"] == %{"Database" => "MySQL"}

      for attributes <- [nil, "text", %{"Unknown" => "x"}, %{"Database" => 1}] do
        conn = request(secret, :patch, path, %{attributes: attributes})
        assert %{"attributes" => [_ | _]} = error(conn, 422)["fields"]
      end
    end

    test "a component name that exists already", %{secret: secret} do
      conn = request(secret, :post, "/components", %{name: "S", description: "D"})
      assert error(conn, 422)["fields"]["name"]
    end

    test "the body must be a JSON object", %{secret: secret, ids: ids} do
      path = "/assets/#{ids["assets"]}"
      assert error(request(secret, :patch, path, [1]), 400)

      conn =
        build_conn()
        |> put_req_header("authorization", "Bearer #{secret}")
        |> put_req_header("content-type", "application/x-www-form-urlencoded")
        |> patch("/api/v1" <> path, "name=Changed")

      assert error(conn, 415)
    end

    test "broken JSON has the same error format", %{secret: secret} do
      {400, _headers, body} =
        assert_error_sent 400, fn ->
          build_conn()
          |> put_req_header("authorization", "Bearer #{secret}")
          |> put_req_header("accept", "application/json")
          |> put_req_header("content-type", "application/json")
          |> post("/api/v1/assets", ~s({"name":))
        end

      assert %{"error" => %{"code" => "bad_request"}} = Jason.decode!(body)
    end
  end

  test "an unknown path or method", %{secret: secret, ids: ids} do
    assert error(request(secret, :get, "/unknown"), 404)
    assert error(request(secret, :put, "/assets/#{ids["assets"]}"), 404)
    assert Repo.get!(ThreatShield.Assets.Asset, ids["assets"])
  end

  describe "keys" do
    test "are set once, returned, and used as a filter", %{secret: secret, ids: ids} do
      for kind <- @kinds do
        path = "/#{kind}/#{ids[kind]}"
        assert json_response(request(secret, :get, path), 200)["data"]["key"] == nil
        assert json_response(request(secret, :get, "/#{kind}?key=X-1"), 200)["total"] == 0

        conn = request(secret, :patch, path, %{key: "x-1"})
        assert json_response(conn, 200)["data"]["key"] == "X-1"

        conn = request(secret, :get, "/#{kind}?key=x-1")
        assert %{"total" => 1, "data" => [entity]} = json_response(conn, 200)
        assert entity["id"] == ids[kind]

        # a client can send back what it has read
        assert json_response(request(secret, :patch, path, entity), 200)

        for key <- ["X-2", nil] do
          response = json_response(request(secret, :patch, path, %{key: key}), 422)
          assert response["error"]["fields"] == %{"key" => ["cannot be changed"]}
        end
      end
    end

    test "are accepted for new entities, but only once", %{secret: secret} do
      body = %{name: "New", description: "Text", key: "a-5"}
      assert json_response(request(secret, :post, "/assets", body), 201)["data"]["key"] == "A-5"

      response = json_response(request(secret, :post, "/assets", body), 422)
      assert response["error"]["fields"] == %{"key" => ["is already used"]}

      response = json_response(request(secret, :post, "/assets", %{body | key: 5}), 422)
      assert response["error"]["fields"] == %{"key" => ["is invalid"]}
    end
  end

  describe "the component tree" do
    test "places components below others and filters by it",
         %{secret: secret, ids: ids, foreign_ids: foreign_ids} do
      system = ids["components"]
      body = %{name: "Part", description: "D", parent_id: system, kind: "hardware"}
      part = json_response(request(secret, :post, "/components", body), 201)["data"]
      assert %{"parent_id" => ^system, "kind" => "hardware", "stereotype" => nil} = part

      ids_of = fn query ->
        conn = request(secret, :get, "/components?" <> query)
        for entity <- json_response(conn, 200)["data"], do: entity["id"]
      end

      assert ids_of.("system=true") == [system]
      assert ids_of.("system=false") == [part["id"]]
      assert ids_of.("parent_id=#{system}") == [part["id"]]
      assert error(request(secret, :get, "/components?system=yes"), 400)

      # a part from another organisation, and a loop
      conn = request(secret, :post, "/components", %{body | parent_id: foreign_ids["components"]})

      assert error(conn, 422)["fields"] == %{
               "parent_id" => ["does not exist in this organisation"]
             }

      conn = request(secret, :patch, "/components/#{system}", %{parent_id: part["id"]})

      assert error(conn, 422)["fields"] == %{
               "parent_id" => ["cannot be the component or one of its parts"]
             }

      conn = request(secret, :patch, "/components/#{part["id"]}", %{stereotype: "library"})
      assert error(conn, 422)["fields"] == %{"stereotype" => ["does not fit the kind hardware"]}

      # null makes it a system
      conn = request(secret, :patch, "/components/#{part["id"]}", %{parent_id: nil})
      assert json_response(conn, 200)["data"]["parent_id"] == nil
    end
  end

  describe "the documentation page" do
    test "is public and allows scripts and requests only for the own server" do
      conn = get(build_conn(), "/api/docs")
      html = html_response(conn, 200)

      assert html =~ ~s(data-url="/api/v1/openapi.json")
      assert html =~ ~s(src="/assets/api_docs.js")

      assert [policy] = get_resp_header(conn, "content-security-policy")
      directives = String.split(policy, "; ")
      assert "default-src 'none'" in directives
      assert "script-src 'self'" in directives
      assert "connect-src 'self'" in directives
    end
  end

  describe "the OpenAPI description" do
    test "is public" do
      response = json_response(get(build_conn(), "/api/v1/openapi.json"), 200)
      assert response["openapi"] == "3.1.0"
    end

    test "groups all operations by defined tags" do
      document = OpenApi.document()

      used =
        for {_path, item} <- document.paths,
            {method, operation} when method != :parameters <- item,
            tag <- operation.tags,
            uniq: true,
            do: tag

      assert Enum.sort(used) == document.tags |> Enum.map(& &1.name) |> Enum.sort()
    end

    test "has the paths of the router" do
      described =
        for {path, item} <- OpenApi.document().paths,
            {method, _} when method != :parameters <- item,
            do: {method, path}

      routes =
        for %{path: "/api/v1" <> path, verb: verb} <-
              Phoenix.Router.routes(ThreatShieldWeb.Router),
            path not in ["/openapi.json", "/*path"],
            do: {verb, String.replace(path, ":id", "{id}")}

      assert Enum.sort(described) == Enum.sort(routes)
    end

    test "has the fields of the responses", %{secret: secret, ids: ids} do
      schemas = OpenApi.document().components.schemas

      for {kind, schema} <- Enum.zip(@kinds, ~w(Component Asset Threat Risk Mitigation)) do
        conn = request(secret, :get, "/#{kind}/#{ids[kind]}")
        data = json_response(conn, 200)["data"]
        assert field_names(data) == field_names(schemas[schema].properties)
      end

      data = json_response(request(secret, :get, "/organisation"), 200)["data"]
      assert field_names(data) == field_names(schemas["Organisation"].properties)
    end
  end
end
