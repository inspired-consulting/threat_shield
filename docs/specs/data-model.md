# Data model

This document grows with the steps of the [plan](../plans/data-model.md). So far it describes
the component tree and keys.

## Components

- A component is the building block of the threat model. Components form a tree of any depth. A
  **system** is a component without a parent, see
  [ADR 0004](../adr/0004-components-instead-of-systems.md). The pages say "System" and "Part",
  the code, the API, and the MCP tools say "component".
- A component belongs to one organisation. Its parent belongs to the same organisation.
- Its name is unique below the same parent. Two systems cannot have the same name either.
- It has a **kind** and an optional **stereotype** that fits the kind:

  | Kind      | Stereotypes                                       |
  |-----------|---------------------------------------------------|
  | software  | sub-system, service, module, library              |
  | hardware  | server, client device, network device, storage    |
  | appliance | none                                              |

  Kind and stereotype do not restrict the nesting. Existing components became software.
- Only software has **attributes**, for example "Database". The names are defined in
  `ThreatShield.Components.Component`. A change to another kind removes them.
- **Moving:** the form "Edit" and the API change the parent. The parts move along. A component
  cannot be placed below itself or one of its parts. The moves of an organisation run one after
  another (a lock on its row), so two moves at the same time cannot create a loop either.
- **Deleting** a component deletes its parts, with their assets and threats, as ADR 0001
  describes it for systems.
- The page of the organisation lists the systems. The page of a component shows its parts as a
  tree in the tab "Parts", and the breadcrumbs show the path. The lists of components in other
  forms show the path, for example "Web shop / Payment service".
- An asset and a threat can belong to one component of the same organisation. The delete rules
  are in [ADR 0001](../adr/0001-delete-rules-for-system-and-asset-references.md).
- The AI prompts name the kind and the path of a component.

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
