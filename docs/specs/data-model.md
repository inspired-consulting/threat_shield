# Data model

This document grows with the steps of the [plan](../plans/data-model.md). So far it describes
components and keys.

## Components

- A component is the building block of the threat model. A **system** is a component without a
  parent, see [ADR 0004](../adr/0004-components-instead-of-systems.md).
- There are no parents yet, so every component is a system. The pages say "System", and the
  code, the API, and the MCP tools say "component".
- A component belongs to one organisation. Its name is unique there.
- It has a description and attributes, for example "Database". The names of the attributes are
  defined in `ThreatShield.Components.Component`.
- An asset and a threat can belong to one component of the same organisation. The delete rules
  are in [ADR 0001](../adr/0001-delete-rules-for-system-and-asset-references.md).

## Keys

Components, assets, threats, risks, and mitigations can have a readable key, such as `R-01`.
People use it in documents and tickets, and other tools use it to find an entity. The internal
`id` stays.

- A key is optional. It starts with a letter, has only letters, digits, and hyphens, and at most
  20 characters. It is stored in upper case, so `r-01` and `R-01` are the same key.
- It is unique per organisation and kind of entity. It cannot be changed or removed once it is
  set. An entity without a key can get one later.
- The form of a new entity suggests the next number, with the prefix `C`, `A`, `T`, `R`, or `M`.
  The user can enter another key. If somebody else has used it in the meantime, the form shows an
  error.
- Entities from AI suggestions and the demo data get the next key automatically. API and MCP
  clients have to send a key if they want one.
- A counter per organisation and kind (`key_counters`) holds the highest number of all keys with
  the usual prefix. So the number of a deleted entity is not suggested again. But a user or an
  import can enter it, for example to restore the entity.
- The lists, the detail pages, the Excel export, the API, and the MCP tools show the key. API and
  MCP can filter by it.

`ThreatShield.Keys` holds these rules. The contexts save entities with its functions, so that each
key is counted. Risks and mitigations have an `organisation_id` for the unique index.
