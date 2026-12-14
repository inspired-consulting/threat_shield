# 0004 Components instead of systems

**Status:** Proposed (2026-12-14)

## Context

A system is a flat entry below an organisation. Users cannot describe its parts, for example a
service, a library, or the server it runs on. So a threat to one library is entered for the
whole system. It is also unclear whether a server is a system or an asset.

## Decision

- The building block is the **component**. Components form a tree of any depth.
- A **system is a component without a parent**. It is not stored as a type of its own.
- A component has a kind (software, hardware, appliance) and an optional stereotype, for
  example service or library. They do not restrict the nesting.
- An **asset is information** that we want to protect. A component stores, processes, or
  transports it. ISO 27005 makes the same distinction between primary and supporting assets.

## Consequences

- A threat can apply to a whole system or only to one library.
- Users still see "Systems" as the entry point. In the code, the API, and the MCP tools there
  are only components.
- A component that becomes part of another one is no longer a system.
- A library that several systems use has no single parent. It is kept in a top-level component
  such as "Shared libraries", until there is a relation "uses".
- The app does not replace an inventory. A component is worth an entry if it has its own
  threats or handles an asset that needs protection.

## Rejected alternatives

- **Separate tables for systems, components, and hardware.** Every link, page, and API path
  would exist several times.
- **"System" as a stereotype.** It could contradict the position in the tree.
- **A graph with several parents.** Paths, breadcrumbs, and deleting would be ambiguous. Other
  relations ("uses", "runs on") can be added as a table of their own.
