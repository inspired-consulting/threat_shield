defmodule ThreatShield.AI do
  alias ThreatShield.Accounts.{Organisation, User}
  alias ThreatShield.Threats.Threat
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Risks.Risk
  alias ThreatShield.Mitigations.Mitigation
  alias ThreatShield.Components.Component
  alias ThreatShield.Scope
  alias ThreatShield.Quotas.QuotaManager

  require Logger

  @open_ai_model "gpt-3.5-turbo"
  # @open_ai_model "gpt-4-turbo-preview"

  @schemas %{assets: Asset, threats: Threat, risks: Risk, mitigations: Mitigation}

  # The changesets of these schemas allow names of up to 60 characters
  @max_name_length 60

  # The explanation of each kind of entity that is sent with a request
  @info %{
    assets: "  Assets are valuable resources or data, that need to be protected.\n",
    threats:
      "Threats are any potential event or action that can compromise the security of a system, organisation, or individual. Threats are not the negative outcome, i.e. not the loss, damage, or harm resulting from the exploitation of vulnerabilities by threats.",
    risks:
      "Risks are the potential negative outcome — loss, damage, or harm resulting from the exploitation of vulnerabilities by threats.\n",
    mitigations:
      "Mitigations are strategies and measures put in place to mitigate the risks of a particular threat.\n"
  }

  @quota_ai_requests_per_month "ai_requests_per_month"

  @doc """
  Runs an AI task for the scope: checks the right `:use_ai` and the quotas, records the
  usage, and calls `fun`.

  Returns `{:ok, result}` with the result of `fun`, `{:error, :not_allowed}`, or
  `{:error, :quota_exceeded}`.

  The call blocks until `fun` has returned. Run it in a separate process, for
  example with `ThreatShieldWeb.AiSuggestions.request/3`.
  """
  def run_task(%Scope{organisation: %Organisation{} = org, user: %User{} = user}, fun)
      when is_function(fun, 0) do
    case QuotaManager.use_quota(
           user,
           org,
           :use_ai,
           @quota_ai_requests_per_month,
           1.0,
           "AI request"
         ) do
      {:ok, _usage} ->
        {:ok, fun.()}

      {:error, reason} when reason in [:quota_exceeded, :not_allowed] ->
        Logger.warning("AI request refused for organisation #{org.id}: #{reason}")
        {:error, reason}
    end
  end

  defp get_general_job_description(%Organisation{} = organisation) do
    """
    You are a threat modelling assistant at "#{organisation.name}".
    #{Organisation.describe(organisation)}
    """
  end

  defp get_response_format_description(resource_name_plural) do
    """
    Your response should comprise five response items, each item has a name and a description. The name should be up to 40 characters, the descriptions should be between 400 and 1000 characters long. The result must be valid JSON in this format:

    {"#{resource_name_plural}": [{"name": _, "description": _}, _ ]}
    """
  end

  # Suggestions for assets, threats, risks, and mitigations
  #
  # These functions return a list of entities, or `{:error, reason}` if the request failed or
  # the response has another format.

  def suggest_assets(%Scope{} = scope) do
    case scope do
      %{component: %Component{} = component} ->
        suggest(:assets, component.organisation, component.assets,
          info:
            "  Assets are valuable resources or data for a particular component, that need to be protected.\n",
          focus: " The assets should be specific to #{component_text(component)}."
        )

      %{organisation: %Organisation{} = organisation} ->
        suggest(:assets, organisation, organisation.assets)
    end
  end

  def suggest_threats(%Scope{} = scope) do
    # order is important here, as the most specific scope should be matched first
    case scope do
      %{asset: %Asset{} = asset, component: %Component{} = component} ->
        suggest(:threats, asset.organisation, asset.threats,
          focus:
            " The threats should be specific to #{component_text(component)} and #{asset_text(asset)}."
        )

      %{asset: %Asset{} = asset} ->
        suggest(:threats, asset.organisation, asset.threats,
          focus: " The threats should be specific to #{asset_text(asset)}."
        )

      %{component: %Component{} = component} ->
        suggest(:threats, component.organisation, component.threats,
          focus: " The threats should be specific to #{component_text(component)}."
        )

      %{organisation: %Organisation{} = organisation} ->
        suggest(:threats, organisation, organisation.threats)
    end
  end

  def suggest_risks_for_threat(%Scope{} = _scope, %Threat{} = threat) do
    suggest(:risks, threat.organisation, threat.risks,
      focus: ~s( The risks should relate exclusively to the threat "#{threat.name}".)
    )
  end

  def suggest_mitigations_for_risk(%Scope{} = _scope, %Risk{} = risk) do
    component_exclusivity =
      case risk.threat.components do
        [] ->
          ""

        components ->
          all =
            case risk.threat.organisation do
              %Organisation{components: all} when is_list(all) -> all
              _ -> components
            end

          texts = Enum.map_join(components, ", ", &component_text(&1, all))

          """
          The relevant components in this context are: #{texts}.
          """
      end

    suggest(:mitigations, risk.threat.organisation, risk.mitigations,
      focus:
        ~s( The mitigations should relate exclusively to the risk "#{risk.name}" and the threat "#{risk.threat.name}".),
      extra: component_exclusivity
    )
  end

  # The component with its kind and its place in the tree, if the organisation has its
  # components loaded
  defp component_text(%Component{organisation: %Organisation{components: all}} = component)
       when is_list(all),
       do: component_text(component, all)

  defp component_text(%Component{} = component), do: ~s(the component "#{component.name}")

  defp component_text(%Component{} = component, all),
    do:
      ~s(the #{Component.kind_label(component)} component "#{Component.path_name(component, all)}")

  # The asset with its classification and protection need, if they are set
  defp asset_text(%Asset{} = asset) do
    levels =
      for field <- Asset.protection_fields(), level = Map.get(asset, field), level != nil do
        "#{field} #{Asset.level_label(level)}"
      end

    details =
      [
        asset.classification &&
          "classification #{Asset.classification_label(asset.classification)}",
        levels != [] && "protection need: " <> Enum.join(levels, ", ")
      ]
      |> Enum.filter(&is_binary/1)

    case details do
      [] -> "the asset '#{asset.name}'"
      _ -> "the asset '#{asset.name}' (#{Enum.join(details, "; ")})"
    end
  end

  # Asks for five suggestions of the given kind.
  #
  # `existing` are the entities of this kind that are known already. Options:
  #   * `:info` - replaces the default explanation of the kind
  #   * `:focus` - a sentence that narrows the assignment, e.g. to one system
  #   * `:extra` - a further part at the end of the prompt
  defp suggest(kind, %Organisation{} = organisation, existing, opts \\ []) do
    {system_prompt, user_prompt} = prompts(kind, organisation, existing, opts)

    make_chatgpt_request(system_prompt, user_prompt, &get_suggestions_from_response(&1, kind))
  end

  defp prompts(kind, %Organisation{} = organisation, existing, opts) do
    plural = Atom.to_string(kind)

    existing_names =
      if Enum.empty?(existing) do
        ""
      else
        "I already know about the following #{plural}:\n\n" <>
          Enum.map_join(existing, "\n", fn e -> e.name end)
      end

    assignment =
      "Please suggest five additional #{plural} that are different from the existing ones." <>
        Keyword.get(opts, :focus, "") <> "\n"

    user_prompt =
      ([
         get_response_format_description(plural),
         Keyword.get(opts, :info, @info[kind]),
         existing_names,
         assignment
       ] ++ List.wrap(opts[:extra]))
      |> Enum.join(" ")

    {get_general_job_description(organisation), user_prompt}
  end

  # OpenAI

  defp make_chatgpt_request(system_prompt, user_prompt, response_extractor) do
    messages =
      [
        %{
          role: "system",
          content: system_prompt
        },
        %{
          role: "user",
          content: user_prompt
        }
      ]

    case open_ai_client().chat_completion(
           model: @open_ai_model,
           messages: messages
         ) do
      {:ok, response} ->
        response_extractor.(response)

      {:error, reason} ->
        Logger.error("Request to OpenAI failed: #{inspect(reason)}")
        {:error, reason}
    end
  end

  # The client module can be replaced in the configuration, e.g. for tests.
  defp open_ai_client() do
    Application.get_env(:threat_shield, :open_ai_client, ThreatShield.OpenAIClient)
  end

  defp get_suggestions_from_response(response, kind) do
    root_key = Atom.to_string(kind)

    with %{choices: [%{"message" => %{"content" => content}} | _]} when is_binary(content) <-
           response,
         {:ok, %{^root_key => items}} when is_list(items) <- Jason.decode(content) do
      # an incomplete item is left out
      for %{"name" => name, "description" => description}
          when is_binary(name) and is_binary(description) <- items do
        struct(@schemas[kind],
          name: String.slice(name, 0, @max_name_length),
          description: description
        )
      end
    else
      _ ->
        Logger.error("Unexpected format of the response from OpenAI for #{root_key}")
        {:error, :unexpected_response}
    end
  end
end
