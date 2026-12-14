# Plan: new data model

**Status:** in progress. Done: step 1 ([demo data](../specs/demo-data.md)), step 2
(components instead of systems), and step 3 (keys). Last updated 2026-12-14.

The goal is a model that describes real systems and the risk management of an organisation,
without entering things twice. It covers the issues #186, #187, #188, #190, #191, and #200, and
prepares #189, #192, and #195.

The steps may change the API and the MCP tools without compatibility, and may drop existing
data.

Decisions: [ADR 0004](../adr/0004-components-instead-of-systems.md) (components) and
[ADR 0005](../adr/0005-many-to-many-links.md) (links).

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
- **Kind and stereotype:** software (sub-system, service, module, library), hardware (server,
  client device, network device, storage), and appliance (no stereotypes).
- **Rating:** likelihood and impact, each from 1 to 5. The risk level is calculated from both.
  An organisation can change the names and descriptions of the levels, and the limits between
  low, medium, and high.
- **Protection need of an asset:** three values from 1 to 5. The overall value is the highest
  one and is not stored.
- **Risk status:** identified, assessed, in treatment, closed. **Treatment:** reduce, avoid,
  share, accept.
- **Cost estimate:** cost per event and events per year, both optional. It does not change the
  risk level.
- **Owner:** a member of the organisation, or a free text such as a role. When the member
  leaves, the entry shows that it has no owner.

## Steps

Each step is one PR that can be tested in the running app. It includes the pages, the AI
prompts, the Excel export, the API with its documentation, the MCP tools, and tests with a
second organisation and a viewer.

4. **Component tree.** Parent, kind, and stereotype; the tree on the page of a system;
   breadcrumbs with the path; moving a component.
   - The parent must belong to the same organisation, and a move must not create a loop, also
     not with two moves at the same time.
   - A name is unique below the same parent.
   - The attributes of today's systems apply only to software.
5. **Links.** Threats and assets with several components, threats with several assets. Pages
   and paths of threats and assets no longer depend on a system. The page of a component also
   shows the threats of its parts and of the assets in it, and names where they come from.
6. **Assets.** Protection need, classification, owner, and reviews.
7. **Risks.** Scale of the organisation, current and target rating, treatment, status, owner,
   and reviews. The risk board shows a matrix.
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
| Is a scale with exactly five levels enough?               | Yes, a variable size makes the limits and the matrix harder |
| Do we keep the cost estimate?                             | Yes, as optional fields                 |
| Can an organisation define its own classification levels? | Not now: public, internal, confidential, strictly confidential |
