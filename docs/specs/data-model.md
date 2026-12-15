# Data model

This document grows with the steps of the [plan](../plans/data-model.md). So far it describes
the component tree, the links, assets, risks, and keys.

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
- **Deleting** a component deletes its parts. Their assets and threats stay, only the links
  are removed, see [ADR 0005](../adr/0005-many-to-many-links.md).
- The page of the organisation lists the systems. The page of a component shows its parts as a
  tree in the tab "Parts", and the breadcrumbs show the path. The lists of components in other
  forms show the path, for example "Web shop / Payment service".
- The AI prompts name the kind and the path of a component.

## Links

Threats, assets, and components are linked many-to-many, see
[ADR 0005](../adr/0005-many-to-many-links.md):

| Entity | Linked to                                                  | Table               |
|--------|------------------------------------------------------------|---------------------|
| Threat | any number of components and assets                        | `threat_components`, `threat_assets` |
| Asset  | any number of components, where it is stored or processed  | `asset_components`  |

- All entities belong to the organisation. Links connect only entities of the same organisation.
  `ThreatShield.Links` checks this.
- The forms "Edit" of threats and assets select the links. An empty selection removes all links.
  The API and the MCP tools take lists of ids (`component_ids`, `asset_ids`); a list replaces
  the links, a missing list keeps them.
- Deleting a component or an asset removes only its links. Entities without a link stay in the
  lists of the organisation, marked as "not linked".
- The pages and paths of threats and assets do not depend on a component, for example
  `/organisations/1/threats/7`. Their detail pages list the linked entities.
- The page of a component lists the threats and assets of the component and of its parts, and
  the threats of the assets in it. A column names the source: "this component", a part, or an
  asset.
- A new threat or asset that is created on the page of a component or an asset is linked to it.
  So are AI suggestions there.
- The Excel export lists the names of the linked entities. The prompt for mitigations names all
  components of the threat.

## Assets

An asset is information that needs protection, for example customer data. The technology that
stores or processes it is a component, see [Links](#links). The assets of an organisation are
its asset inventory.

| Field           | Values                                                             |
|-----------------|--------------------------------------------------------------------|
| Confidentiality, integrity, availability | 1 very low, 2 low, 3 medium, 4 high, 5 very high, or not rated |
| Protection need | the highest of the three values, calculated and not stored        |
| Classification  | public, internal, confidential, strictly confidential, or none    |
| Owner           | a member of the organisation or a text, see below                  |
| Last and next review | dates                                                         |

- **Owner:** a member of the organisation or a text such as a role, not both, see
  [ADR 0006](../adr/0006-owner-as-member-or-text.md). When the member leaves the organisation,
  the asset has no owner. `ThreatShield.Owner` holds these rules.
- **Review:** a review is overdue when the date of the next review has passed. The list and the
  detail page show it.
- The list of assets shows the classification, the owner, and the protection need. The prompt
  for threat suggestions names the classification and the protection need of the asset.
- The API and the MCP tools return `protection_need` and `owner_name` as read-only fields. They
  can filter by `classification` and `owner_member_id`. The organisation lists its members with
  their ids.
- The old fields `criticality_*` (0 to 5) were replaced. Theft and publication became
  confidentiality, loss became availability, rounded; 0 became "not rated".

## Risks

A risk belongs to one threat and applies to everything that its threat is linked to.

| Field              | Values                                                              |
|--------------------|---------------------------------------------------------------------|
| Status             | identified, assessed, in treatment, closed                          |
| Treatment          | reduce, avoid, share, accept, or not decided                        |
| Current rating     | likelihood and impact, each from 1 to 5, or not rated               |
| Target rating      | likelihood and impact after the treatment                           |
| Reason for the rating | text                                                             |
| Cost estimate      | cost per event and events per year, both optional                   |
| Owner, reviews     | as for assets: a member or a text, last and next review             |

- **Score and level:** the score is likelihood × impact, from 1 to 25. The limits of the
  organisation give the level: low, medium, or high. Score and level are calculated and not
  stored. The cost estimate does not change them.
- **Risk scale:** each organisation has a scale with five levels of likelihood and of impact,
  each with a name and a description, and the limits for medium and high. Without its own
  scale, an organisation uses the default scale (`ThreatShield.Risks.RiskScale.default/0`):
  medium from 5, high from 10. Only owners of the organisation change the scale, on the page
  "Risk scale" (`/organisations/:id/risk-scale`); the other members see it there. A change
  keeps the ratings and changes only names and levels.
- The form shows the description of the selected level. The list of risks shows the current and
  the target score in the color of the level, the treatment, and the owner.
- **Risk board:** two matrices of likelihood and impact, for the current and the target rating,
  with links to the risks in each cell. Further: risks by status, top 10 by score and by expected
  cost per year, and a summary with high risks, risks without owner, and overdue reviews.
- The API and the MCP tools return `score`, `level`, `target_score`, `target_level`, and
  `owner_name` as read-only fields. They filter risks by `status`, `treatment`, and
  `owner_member_id`. The organisation returns its `risk_scale`, which cannot be changed there.
- Migration: severity (0 to 5) became the impact, rounded; 0 became "not rated". `probability`
  and `estimated_cost` were renamed to `events_per_year` and `cost_per_event`. The status
  "mitigated" became "closed" with the treatment "reduce", "accepted" became "closed" with
  "accept".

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
