# 0006 The owner is a member or a text

**Status:** Accepted (2026-12-15).

## Context

Assets, risks, and mitigations get an owner (steps 6 to 8 of the [plan](../plans/data-model.md)).
An ISMS needs a person who is responsible. Often this person has no account in ThreatShield,
or the responsibility belongs to a role, such as "Head of sales".

## Decision

- An owner is either a membership of the organisation (`owner_member_id`) or a free text
  (`owner_text`), not both.
- The reference points to the membership, not to the user. When the member leaves the
  organisation, the database sets the reference to null (`ON DELETE SET NULL`), and the entity
  has no owner. A user who joins again does not become the owner again.
- `ThreatShield.Owner` checks that the membership belongs to the organisation of the entity.
- The API and the MCP tools return the members of the organisation, so that clients know the
  ids.

## Consequences

- An owner who leaves disappears without a trace. The pages show "no owner", so somebody has to
  choose a new one.
- A text owner cannot be checked and does not change when the person changes.

## Rejected alternatives

- **Reference the user.** A user who leaves the organisation would stay the owner, and every
  query would have to check the membership.
- **Only a text.** Simple, but no list of "my assets" later, and no link to a person who can be
  notified.
- **Keep the name of a member who left as text.** It keeps a hint, but the entry looks owned
  although nobody in the organisation is responsible.
