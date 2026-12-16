# 0007 The audit trail is recorded by database triggers

**Status:** Accepted (2026-12-16).

## Context

Issue #182 asks for a history of all changes: who changed what and when, also after an entity is
deleted. It serves as evidence, for example for risk ratings and risk acceptance.

Many changes do not pass through an Ecto changeset:

- The database deletes dependent rows (`ON DELETE CASCADE`): the risks of a threat, the parts of
  a component, and the links of a deleted entity.
- The links are separate tables (`threat_components`, `mitigation_risks`, …).
- The delete functions of the contexts use `Repo.delete_all`.

## Decision

- The library [Carbonite](https://hex.pm/packages/carbonite) records the changes with PostgreSQL
  triggers on every table of the threat model, the link tables, and the memberships. Row-level
  triggers also fire for rows that the database deletes by cascade.
- Each database transaction that writes to such a table first inserts a Carbonite transaction
  with the acting user. A write without it fails, because of a foreign key of Carbonite. So a
  forgotten write path fails in the tests instead of leaving a gap in the trail.
- The contexts insert this transaction, since they receive the actor anyway. Writes that run
  outside a transaction today, such as the delete functions, get one.
- The tables of the trail are written only by the triggers. The app has no function that
  changes or deletes their rows.
- Link tables have no `id`; their triggers store the composite primary key.

## Consequences

- The trail is complete for the tracked tables, independent of the code path.
- The entries hold rows and ids, not names. The pages need code to show a readable history,
  for example the name of a linked entity at the time of the change.
- Each write costs one more insert and the trigger work.
- Data migrations must insert a Carbonite transaction, too.
- A new table of the threat model needs a trigger in its migration.
- Carbonite needs PostgreSQL 13 or newer. Production runs 15.

## Open

How long entries are kept, and how the name of a deleted user is handled, are decided
separately.

## Rejected alternatives

- **Own code in the contexts** (a table `audit_events`, written by the save functions). The
  entries would be readable, but cascaded deletes and removed links are missing unless every
  place records them by hand, and a new write path can forget it.
- **Ecto libraries that wrap the `Repo` calls** (`ex_audit`, `paper_trail`). Same gaps as own
  code, and their maintenance is unclear.
- **Own triggers without a library.** Possible, but Carbonite already solves the transaction
  record, the trigger configuration, and the queries.
