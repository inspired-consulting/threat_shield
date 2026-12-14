# 0003 Own implementation of the MCP endpoint

**Status:** Proposed (2026-12-14)

## Context

AI clients such as Claude should read and change the threat model. They use the Model Context
Protocol (MCP). Since the version 2026-07-28, the protocol has no sessions: each request
stands on its own. We need only tools, which are calls with one answer.

## Decision

- We implement the protocol ourselves, in one controller. It answers every request with one
  JSON object.
- It supports the version 2026-07-28, and older clients that start with `initialize`.
- Clients use the personal API tokens of [ADR 0002](0002-personal-api-tokens.md).

## Consequences

- No new dependency, process, or table. Tokens, roles, and the request limit are the same as
  for the REST API.
- We must follow changes of the protocol ourselves.
- Clients that support only OAuth cannot connect.

## Rejected alternatives

- **The library Anubis MCP.** It supports several protocol versions, and more than tools. It is
  the better choice when we need streams, prompts, or resources. For five methods it is more
  than we need.
- **OAuth now.** It is easier for users of some clients, but needs an authorization server in
  the app.
