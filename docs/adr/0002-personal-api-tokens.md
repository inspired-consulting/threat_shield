# 0002 Personal tokens for the REST API

**Status:** Proposed (2026-12-14)

## Context

API clients need a way to authenticate. The contexts expect an acting user in every
function and check the rights with the membership of this user. AI usage is also recorded
for a user.

## Decision

- A client authenticates with a **personal API token**. It belongs to a membership, so it
  gives access to one organisation, with the current role of the user.
- When the membership is deleted, the database deletes its tokens.
- The database stores only a hash of the token. Each token expires, after at most one
  year, and can be limited to read access.

## Consequences

- The existing access rules apply to the API without a second implementation.
- A change of the role has an immediate effect on the tokens of the user.
- An integration stops when its user leaves the organisation. An integration that must
  continue needs its own user account.

## Rejected alternatives

- **Tokens that belong to the organisation.** They do not depend on a person, but every
  context function would need a second kind of actor, and changes could not be traced to
  a user.
- **Login with email and password for each client.** Clients would store the password,
  and access could not be limited to one organisation or to reading.
- **OAuth 2.** The right choice for applications of third parties that act for many users,
  but too much for scripts and single integrations.
