defmodule ThreatShield.OpenAIClientTest do
  # Changes the application environment, so it does not run async.
  use ExUnit.Case

  alias ThreatShield.OpenAIClient

  defmodule FakeServer do
    @moduledoc false
    import Plug.Conn

    def init(opts), do: opts

    def call(conn, opts) do
      {:ok, body, conn} = read_body(conn)
      send(opts[:test], {:request, conn.method, conn.request_path, conn.req_headers, body})
      Process.sleep(opts[:delay] || 0)
      send_resp(conn, opts[:status], opts[:body])
    end
  end

  @params [model: "some-model", messages: [%{role: "user", content: "Hello"}]]

  # Starts a server that gives the same answer to every request.
  defp start_server(opts) do
    ref = :"open_ai_#{System.unique_integer([:positive])}"
    plug = {FakeServer, Keyword.put(opts, :test, self())}

    start_supervised!(
      {Plug.Cowboy, scheme: :http, plug: plug, options: [port: 0, ip: {127, 0, 0, 1}, ref: ref]}
    )

    configure(base_url: "http://127.0.0.1:#{:ranch.get_port(ref)}")
  end

  defp configure(config) do
    previous = Application.get_env(:threat_shield, OpenAIClient)
    config = Keyword.merge([api_key: "secret-key"], config)
    Application.put_env(:threat_shield, OpenAIClient, config)

    on_exit(fn ->
      if previous,
        do: Application.put_env(:threat_shield, OpenAIClient, previous),
        else: Application.delete_env(:threat_shield, OpenAIClient)
    end)

    config
  end

  test "sends the request and returns the choices" do
    start_server(status: 200, body: ~s({"id": "1", "choices": [{"message": {"content": "Hi"}}]}))

    assert OpenAIClient.chat_completion(@params) ==
             {:ok, %{choices: [%{"message" => %{"content" => "Hi"}}]}}

    assert_received {:request, "POST", "/v1/chat/completions", headers, body}
    assert {"authorization", "Bearer secret-key"} in headers
    assert {"content-type", "application/json"} in headers
    refute List.keymember?(headers, "openai-organization", 0)

    assert Jason.decode!(body) == %{
             "model" => "some-model",
             "messages" => [%{"role" => "user", "content" => "Hello"}]
           }
  end

  test "sends the organization key if there is one" do
    config = start_server(status: 200, body: ~s({"choices": []}))
    configure(Keyword.put(config, :organization_key, "org-1"))

    assert {:ok, %{choices: []}} = OpenAIClient.chat_completion(@params)
    assert_received {:request, _, _, headers, _}
    assert {"openai-organization", "org-1"} in headers
  end

  test "returns the error of OpenAI" do
    start_server(status: 429, body: ~s({"error": {"message": "Rate limit reached"}}))

    assert OpenAIClient.chat_completion(@params) ==
             {:error, %{"error" => %{"message" => "Rate limit reached"}}}
  end

  test "returns the status and the body of an unexpected response" do
    start_server(status: 502, body: "<html>Bad gateway</html>")

    assert OpenAIClient.chat_completion(@params) ==
             {:error, %{status_code: 502, body: "<html>Bad gateway</html>"}}
  end

  test "returns an error if the server does not answer in time" do
    config = start_server(status: 200, body: "{}", delay: 500)
    configure(Keyword.put(config, :receive_timeout, 50))

    assert OpenAIClient.chat_completion(@params) == {:error, :timeout}
  end

  test "returns an error if there is no connection" do
    # port 1 is reserved, and nothing listens on it
    configure(base_url: "http://127.0.0.1:1")

    assert OpenAIClient.chat_completion(@params) == {:error, :econnrefused}
  end
end
