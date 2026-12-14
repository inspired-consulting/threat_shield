# Data model

This document grows with the steps of the [plan](../plans/data-model.md). So far it describes
only components.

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
