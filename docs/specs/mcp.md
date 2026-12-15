# MCP endpoint

AI clients can read, create, and update the threat model of one organisation with the Model
Context Protocol (MCP). The endpoint is `/api/mcp`. See
[ADR 0003](../adr/0003-own-mcp-endpoint.md) for the decision.

## Connecting a client

The client needs a token of the page "API tokens" in the user menu (see
[REST API](rest-api.md)), as the header `Authorization: Bearer <token>`. For Claude Code:

```bash
claude mcp add --transport http threatshield https://app.threatshield.eu/api/mcp \
  --header "Authorization: Bearer $TOKEN"
```

Before you connect a client, note:

- **The data goes to the AI provider of the client.** This is not the provider that
  ThreatShield uses for its own suggestions.
- **Use a read-only token** if the client does not need to change data. A text in the threat
  model can contain instructions that mislead the AI model.

## Tools

| Tool                                         | Available for                                    |
|----------------------------------------------|--------------------------------------------------|
| `get_organisation`                           | every token                                      |
| `list_entities`, `get_entity`                | every token                                      |
| `create_<kind>`, `update_<kind>`, `delete_<kind>` | tokens with write access of owners and editors |

`<kind>` is `component`, `asset`, `threat`, `risk`, or `mitigation`. The fields, filters, and rules
are the same as in the REST API, also what a delete removes. `delete_<kind>` returns the kind, id,
key, and name of the deleted entity. Two things differ, because AI
models make such mistakes: an unknown argument is an error, and `null` as a filter is ignored.

If a call fails, the result has `isError: true` and a text that explains the problem.

## Protocol

- Transport "Streamable HTTP": each `POST` gets one JSON object. There are no streams and no
  sessions, so `GET` and `DELETE` return 405.
- Version 2026-07-28: `server/discover`, `tools/list`, `tools/call`. The headers must match the
  body, as the specification demands.
- Versions 2025-11-25 and 2025-06-18, for clients that start with `initialize`: also `ping`.
- A request with an `Origin` header of another web page is refused.
- The request limit is shared with the REST API: 120 requests per minute and token.

## Design

- `ThreatShieldWeb.Mcp.McpController` implements the protocol, and `ThreatShieldWeb.Mcp.Tools`
  the tools.
- `ThreatShieldWeb.Api.Entities` holds the operations for the REST API and the tools.
  `OpenApi.input_schema/2` describes the arguments of the writing tools.
