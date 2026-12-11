# Implementation status

## Current increment: student-test repairs and executable runtime

The repository supplies the full development runtime source. Its deployment and
cross-service behavior still require an authenticated learner-equivalent pilot.

| Component | Implementation | Validation boundary |
|---|---|---|
| Student-test repairs | Notebook path/final date check, KQL mapping, replay priming/cohort queries, complete ontology metadata and capacity prerequisites | Earlier observations in [findings](LIVE-TEST-FINDINGS.md); new instructions need a fresh run |
| Core source and release gate | Fabric SQL snapshot pin, Eventhouse cohort adapter, actual pinned Foundry specialists, conditional CMO routing and deterministic final formatter | Local negative/positive transport tests; no CSV fallback on live path |
| Independent core guardrail | Separate hosted service, Copilot SDK session/custom validator, independently read source and bound verdict | SDK constructor/tool callback contracts and tamper checks covered locally; real model/tool run pending |
| Fixture runtime | Separate image/identity/specialists, original frozen scenarios, actual SDK gxp-checks adapter and original export format | Starter bug preserved; repaired/internal/conflicting paths tested with labeled doubles |
| Procurement action | Entra JWT validation, selected Graph lists, confirmed append-only idempotent follow-up, actual receipt and evidence write | Transport tests cover retry/conflicting key/forbidden operations; tenant grants and Studio confirmation trace pending |
| Deployment | Parameterized Foundry/model, private evidence/ACR and action Container App Bicep; digest builds; inert identity initialization and immutable hosted versions | Three templates compile; dual-protocol SDK host constructs locally; image builds/deployments pending |
| Channels | Native Responses + authenticated M365 Activity SDK, typed handoff and Studio/Teams configuration guide | Actual OAuth context propagation, publication and group denial pending |
| Evidence / recovery | Private blob receipt/hash exporter, live-record checker, version inventory, bounded faults and immutable-selector restore | Local checks cover gates and SDK shapes; actual D0–D4 service exports/restore pilot pending |
| Agent 365 governance | Actual ID mapping and source export procedure; inventory helper refuses synthetic non-Foundry entries | Supported registry enrollment, ownership and blocked-agent denial must be verified in the tenant |
| Full learner pilot | Not run for this runtime increment | No delivery-ready, timing, GxP validation or SME approval claim |

Use [Runtime](../Instructions/Runtime.md) for exact repository files, commands,
configuration order, identity grants, channel work and recovery boundaries.
The [readiness contract](../Labfiles/04-caldova-agents/l400-provider-readiness.md)
remains the acceptance checklist. UI consent, connections, publishing and governance
are real tenant work; source code does not create successful evidence for them.

## Provenance

The original import manifest remains unchanged. Reviewed development modifications
to imported files are recorded separately in `tools/development-assets.lock.json`.
The checker verifies both original provenance and the exact approved development hash.

Core and qualification-fixture keep separate identities, datasets, policies and IDs.
The qualification expiry defect and notebook date-repair task remain learner work.
