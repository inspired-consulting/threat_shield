# REST API

Clients can read, create, and update the threat model of one organisation. The API does
not delete entities. All paths start with `/api/v1`. The fields of each entity are
described in the OpenAPI document at `/api/v1/openapi.json`, which is public.

## Tokens

See [ADR 0002](../adr/0002-personal-api-tokens.md) for the decision.

- A user manages their tokens for all organisations on the page "API tokens" in the user menu
  (`/users/api-tokens`). Every member of an organisation can create tokens for it. Nobody sees
  the tokens of other users.
- A token has a name, an access level (read only, or read and write), and a validity of 30,
  90, or 365 days. The app shows the token once, after it is created.
- A token is invalid when it is expired or revoked, or when the user leaves the organisation.
  A password reset (forgotten password) revokes all tokens of the user. A password change in
  the settings does not.

```bash
http -A bearer -a $TOKEN https://app.threatshield.eu/api/v1/assets
```

## Documentation page

`/api/docs` shows the OpenAPI document with [Scalar](https://scalar.com). The page is public.

- Users can enter their token and send requests. These requests read and change real data, so
  the page recommends a read-only token. The token is not stored in the browser.
- The online services of Scalar (proxy, AI assistant, telemetry) are switched off. The
  Content-Security-Policy of the page allows scripts and requests only for our own server.
- The script is a bundle of its own (`assets/js/api_docs.js`), because it is large.
  `mix assets.build` creates it; the watcher of `mix phx.server` does not.
- The page does not cover the [MCP endpoint](mcp.md).

## Paths

| Path                                                          | Methods      |
|---------------------------------------------------------------|--------------|
| `/organisation`                                               | `GET`        |
| `/components`, `/assets`, `/threats`, `/risks`, `/mitigations` | `GET`, `POST` |
| The same paths with `/{id}`                                   | `GET`, `PATCH`, `DELETE` |

The systems of the app are `components`, see [Data model](data-model.md).

The token selects the organisation. An entity of another organisation does not exist for the
client, also if the user is a member there.

## Reading

- One entity: `{"data": {...}}`.
- A list: `{"data": [...], "page": 1, "page_size": 50, "total": 120}`, ordered by id. The
  parameters `page` and `page_size` (at most 100) select the page.
- Filters, all optional. An unknown parameter is an error.

  | Entity      | Filters                                                                |
  |-------------|------------------------------------------------------------------------|
  | all         | `key`                                                                  |
  | component   | `parent_id`, `system` (`true` or `false`)                              |
  | asset       | `component_id` (linked to it), `classification`, `owner_member_id`     |
  | threat      | `component_id`, `asset_id` (linked to it)                              |
  | risk        | `threat_id`, `status`, `treatment`, `owner_member_id`                  |
  | mitigation  | `risk_id` (linked to it), `status`, `owner_member_id`                  |

## Writing

- The body is a JSON object with the content type `application/json`.
- `PATCH` changes only the given fields. `null` clears an optional field.
- A `key` such as `R-01` is optional and can be set only once, see [Data model](data-model.md).
- The `attributes` of a component are replaced as a whole. Only the defined names are allowed,
  and only for software.
- A new `parent_id` moves a component with its parts, `null` makes it a system.
- `component_ids`, `asset_ids`, and `risk_ids` of threats, assets, and mitigations replace all
  links. `[]` removes them.
- A risk needs a `threat_id` when it is created. It cannot be changed later.
- Read-only and unknown fields are ignored, so a client can send back an entity that it has read.
- The owner of an asset, a risk, or a mitigation is `owner_member_id` or `owner_text`, not both.
  The ids of the members are in `GET /organisation`. To change from one to the other, send `null` for the old field.

## Deleting

`DELETE` returns `204` without a body. A second `DELETE` returns `404`. What depends on the entity
is deleted with it, as on the pages:

| Kind       | Also deleted   | Stays, without the link     |
|------------|----------------|-----------------------------|
| component  | its parts      | assets, threats             |
| asset      | -              | threats, components         |
| threat     | its risks      | mitigations                 |
| risk       | -              | mitigations                 |
| mitigation | -              | risks                       |

## Errors

`{"error": {"code": "not_found", "message": "..."}}`. With the status 422, `fields` lists the
messages for each field.

| Status | Reason                                                             |
|--------|--------------------------------------------------------------------|
| 400    | Wrong parameter, or the body is not a JSON object                  |
| 401    | The token is missing or invalid                                    |
| 403    | The role of the user or the token does not allow the change        |
| 404    | The entity, the path, or the method does not exist                 |
| 415    | The content type is not `application/json`                         |
| 422    | Invalid fields, or a reference to an entity that does not exist    |
| 429    | Too many requests. `Retry-After` gives the waiting time in seconds |

The limit is 120 requests per minute and token (`:api_requests_per_minute` in
`config/config.exs`). Each server instance counts on its own.

## Design

- `ThreatShield.ApiTokens` creates and checks the tokens. `ThreatShieldWeb.Api.Auth` holds the
  plugs. They set the assign `:scope`, which the controllers pass to the contexts.
- `ThreatShieldWeb.Api.Entities` holds the operations for all kinds of entities. The
  [MCP endpoint](mcp.md) uses it, too.
- The contexts have `list_page/4` and `fetch_<entity>/2` for the API. Both take a `Scope` and
  return only entities of its organisation.
- `EntityJSON` defines the fields of the responses and `OpenApi` describes them. Tests compare
  both, and the paths with the router.
