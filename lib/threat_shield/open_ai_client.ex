defmodule ThreatShield.OpenAIClient do
  @moduledoc """
  Sends chat completion requests to the OpenAI API.

  Use it only through `ThreatShield.AI`. The module reads its configuration at runtime:

      config :threat_shield, ThreatShield.OpenAIClient,
        # https://platform.openai.com/account/api-keys
        api_key: "...",
        # optional, "Organization ID" on https://platform.openai.com/account/org-settings
        organization_key: "...",
        # optional, longest wait for data from the server, in milliseconds
        receive_timeout: 30_000,
        # optional, for tests
        base_url: "https://api.openai.com"
  """

  @base_url "https://api.openai.com"
  @receive_timeout 30_000

  @doc """
  Requests a chat completion. `params` are the fields of the request body, for example
  `:model` and `:messages`.

  Returns `{:ok, %{choices: choices}}` on success. Otherwise, it returns one of these errors:

    * `{:error, %{"error" => details}}` - OpenAI refused the request
    * `{:error, %{status_code: status, body: body}}` - an unexpected response
    * `{:error, reason}` - the request failed, for example with `:timeout`
  """
  def chat_completion(params) do
    config = Application.get_env(:threat_shield, __MODULE__, [])
    url = Keyword.get(config, :base_url, @base_url) <> "/v1/chat/completions"
    body = params |> Map.new() |> Jason.encode!()

    :post
    |> Finch.build(url, headers(config), body)
    |> Finch.request(ThreatShield.Finch,
      receive_timeout: Keyword.get(config, :receive_timeout, @receive_timeout)
    )
    |> handle_response()
  end

  defp headers(config) do
    organization_headers =
      case config[:organization_key] do
        empty when empty in [nil, ""] -> []
        key -> [{"openai-organization", key}]
      end

    [
      {"authorization", "Bearer #{config[:api_key]}"},
      {"content-type", "application/json"}
      | organization_headers
    ]
  end

  defp handle_response({:ok, %Finch.Response{status: status, body: body}}) do
    case {status, Jason.decode(body)} do
      {200, {:ok, %{"choices" => choices}}} -> {:ok, %{choices: choices}}
      {_, {:ok, %{"error" => _} = error}} -> {:error, error}
      _ -> {:error, %{status_code: status, body: body}}
    end
  end

  defp handle_response({:error, %{reason: reason}}), do: {:error, reason}
end
