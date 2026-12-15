# Plan: new data model

**Status:** in progress. Done: step 1 ([demo data](../specs/demo-data.md)), step 2
(components instead of systems), step 3 (keys), step 4 (component tree), step 5 (links),
step 6 (assets), and step 7 (risks). Last updated 2026-12-15.

The goal is a model that describes real systems and the risk management of an organisation,
without entering things twice. It covers the issues #186, #187, #188, #190, #191, and #200, and
prepares #189, #192, and #195.

The steps may change the API and the MCP tools without compatibility, and may drop existing
data.

Decisions: [ADR 0004](../adr/0004-components-instead-of-systems.md) (components),
[ADR 0005](../adr/0005-many-to-many-links.md) (links), and
[ADR 0006](../adr/0006-owner-as-member-or-text.md) (owner).

## Target

```
Organisation
  ├─ Component ── parent: Component (without a parent: a system)
  ├─ Asset ────── stored or processed in many components
  ├─ Threat ───── affects many components and assets
  │    └─ Risk ── belongs to one threat
  └─ Mitigation ─ reduces many risks
```

| Entity     | Fields, besides name and description                                                   |
|------------|-----------------------------------------------------------------------------------------|
| Component  | parent, kind, stereotype, attributes                                                   |
| Asset      | classification, confidentiality, integrity, availability, owner, last and next review  |
| Threat     | only links                                                                             |
| Risk       | status, treatment, current and target rating, reason, cost estimate, owner, last and next review |
| Mitigation | status, due date, owner, and the existing fields for implementation and verification    |

- **Key:** built, see [Data model](../specs/data-model.md). Moving a component does not change its
  key. Systems and their parts share one numbering.
- **Component tree:** built, see [Data model](../specs/data-model.md).
- **Rating:** built, see [Data model](../specs/data-model.md).
- **Assets:** built, see [Data model](../specs/data-model.md).
- **Owner:** built for assets and risks, see [ADR 0006](../adr/0006-owner-as-member-or-text.md).
  Mitigations use `ThreatShield.Owner` in the same way.

## Steps

Each step is one PR that can be tested in the running app. It includes the pages, the AI
prompts, the Excel export, the API with its documentation, the MCP tools, and tests with a
second organisation and a viewer.

8. **Mitigations.** Links to several risks, due date, and owner. `is_implemented` is removed,
   because the status says the same.

Every step extends the spec [Data model](../specs/data-model.md).

## Later, not part of this plan

- Relations between components: "uses" and "runs on".
- Import and export of an organisation (#192). It finds existing entries by their key, so it
  comes after this plan.
- Risk acceptance with person, reason, and end date (#189).
- Suppliers (#194) and controls (#195).

## Open decisions

| Question                                                  | Recommendation                          |
|-----------------------------------------------------------|-----------------------------------------|
| Are assets only information, and components the technology? | Yes                                   |
| Must a risk name the affected components itself?          | Not now, it uses the links of the threat |
| Is a scale with exactly five levels enough?               | Yes, built so                           |
| Do we keep the cost estimate?                             | Yes, built as optional fields           |
| Can an organisation define its own classification levels? | Not now, the four fixed levels are built |
