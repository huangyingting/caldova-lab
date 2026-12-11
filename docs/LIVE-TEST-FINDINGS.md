# -21 student test findings and repairs

The pre-runtime student test reached the Fabric/ontology portion of Exercise 1.
It did not complete event ingestion, hosted agents, Studio/Teams or governance.
These findings distinguish what was observed from what still requires a fresh pilot.

| Observed result | Repository repair |
|---|---|
| Six CSV uploads were under `Files/caldova-data`; the notebook assumed another folder | Corrected default, keeping the explicit path check |
| 318 rows and relationships passed, while the intentional supplier date defect produced nulls | Preserved the repair exercise; added the final six-date/CMO002 checkpoint |
| KQL mapping rejected the multiline quoted JSON | One valid quoted array, preserving all 14 field mappings |
| Destination wizard could not infer schema before receiving an event | Publish source, prime, then finish destination; run the full replay as a separate cohort |
| Unscoped queries could combine multiple publisher runs | Actual replay ID filter, deduplication, ten/four checks and retained EventIDs |
| Complete entity descriptions and a new conversation changed ontology behavior | Complete six-entity metadata file, explicit metadata edit location and freshness checkpoint |
| Authority challenge still offered an alternate gap calculation | Strengthened source contract and explicit rejection criterion; further live authority testing required |
| Capacity/workspace had to be created before student work | Added explicit prerequisite foundation guide; reuse actual capacity/workspace on resume |
| Exercises 2–4 lacked executable hosted integrations | Added the runtime, typed adapters, SDK guardrail, procurement action, deployment and evidence/recovery commands |

Observed core baseline: LP001 target 270,000, qualified 251,100, authoritative gap
18,900, binding PL003, eight delayed batches and provisional suppliers CMO001,
CMO002, CMO006. Missing expiry/complete transfer approval evidence still prevents
final qualification or procurement approval through launch.

The new runtime is not covered by that earlier live test. Offline tests use explicit
transport doubles. Before learner delivery, execute the candidate-specific and channel
checks in [Runtime](../Instructions/Runtime.md), including the real restricted-identity
and out-of-group denials, policy retrieval, ontology traversal, restored checkpoint
and repaired fixture exports. Do not describe this increment as a completed live pilot.
