# 0005 Threats, assets, and mitigations have several links

**Status:** Accepted (2026-12-16). Supersedes [ADR 0001](0001-delete-rules-for-system-and-asset-references.md).
The links of mitigations to several risks follow in step 8 of the plan.

## Context

A threat belongs to at most one system and one asset, an asset to one system, and a mitigation
to one risk. In practice, ransomware threatens many components, customer data is stored in
several places, and a second login factor reduces many risks. Users must enter these
several times.

## Decision

- These links are many-to-many: threat to component, threat to asset, asset to component, and
  mitigation to risk.
- Threats, assets, and mitigations belong to the organisation. A risk belongs to one threat
  and applies to everything that its threat is linked to.
- Deleting a component deletes its sub-components. Otherwise, deleting removes only the links:
  threats, assets, and mitigations stay. The rules live in the database.

## Consequences

- Deleting a system no longer deletes its threats. Entities without a link stay visible in the
  lists of the organisation, marked as "not linked".
- If a threat has a different impact on two components, it needs two risks, and their texts
  name the component.

## Rejected alternatives

- **Link assets and components to the risk instead of the threat.** More precise, but one more
  step for every risk, and a threat without a risk would have no place. The link can be added
  later without changing the others.
- **Delete threats that lose their last link.** It would silently remove risk assessments.
