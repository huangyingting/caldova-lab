# Assisted -21 end-to-end pilot

Run one requested stage at a time **inside the existing -21 lab desktop**, from the
private development repository. The operator runs terminal steps; the assistant handles
the graphical work through connected local Edge. These scripts never launch or end a lab.

## Start here

Open PowerShell in the existing `mslearn-ai-agent-impact-dev` working folder:

```powershell
git status --short
git branch --show-current
git remote get-url origin
git pull --ff-only
.\scripts\Run-LiveTest.ps1 -Step Configure
```

Use `okalb/mslearn-ai-agent-impact-dev`, branch `development`. If pull reports a conflict,
stop and preserve student edits; do not reset them. Configure asks for the **current**
lab instance, tenant, subscription and assigned resource group. It creates ignored local
configuration, preserving existing service files. We fill actual endpoints, connection
IDs and permissions together as the test progresses.

Then run each preparation stage when requested:

```powershell
.\scripts\Run-LiveTest.ps1 -Step PrepareTools
.\scripts\Run-LiveTest.ps1 -Step SignIn
.\scripts\Run-LiveTest.ps1 -Step Preflight
.\scripts\Run-LiveTest.ps1 -Step Offline
```

PrepareTools creates `.venv-pilot`, installs pinned runtime dependencies and the supplied
event-publisher dependencies, and records installed versions. It needs Python 3.12 with
the Windows Python launcher, or `-PythonExe` with the actual executable. Git, Azure CLI
and ODBC Driver 18 are separate VM prerequisites. The runner does not change execution
policy; use the organization's approved shell/signing process if scripts are blocked.

SignIn is interactive; authentication output is not captured. Before Azure operations,
the runner checks CLI tenant/subscription against the pilot. The lab instance ID remains
operator-declared; this check does not independently certify it or delegated service access.

## Choose one stage

The full configuration, grants and order are in [Runtime](Runtime.md). These stages wrap
those commands. A PASS applies only to that stage, never to the whole lab.

| Stage | Purpose / required options |
|---|---|
| Configure | Create ignored current-lab settings; do not overwrite a previous launch's settings |
| PrepareTools / SignIn / Preflight / Offline | Prepare dependencies, authenticate, inspect local prerequisites and validate the package |
| DeployTemplate | `-Template foundation`, `foundry` or `procurement`, plus `-ParametersFile config/ACTUAL.parameters.local.json`; reuse approved resources already present |
| BuildImages | Build committed, clean source; record actual ACR image digests |
| Initialize | `-Service guardrail`, `orchestrator` or `fixture`; create inert hosted identity and save its actual IDs |
| PinSource | `-Service guardrail`; read actual curated SQL tables and save the source pin |
| Specialists | `-Service orchestrator` or `fixture`, plus `-PlanFile config/ACTUAL-specialists.local.json`; save the actual returned references |
| Deploy / Status | `-Service ...`; create one candidate, then inspect that concrete saved version |
| GuardrailChecks | `-Service guardrail`; valid, changed gap, unknown supplier and wrong-source cases |
| CoreCheck | Invoke/export/check the actual core candidate and its private evidence receipt |
| FixtureChecks | `-Service fixture -FixtureState starter` or `repaired`; run/export exactly three cases |
| FixtureEvaluation | `-Service fixture -FixtureState repaired -InputFile evidence/ACTUAL-registry.json`; original evaluator with real normalized governance evidence |
| FaultChecks | `-FaultMode timeout`, `missing-verdict` or `wrong-version`; create/test one unpromoted fault candidate |
| ExportConnector | `-Service procurement`; prompt for actual API origin, export Swagger v2 |
| Route | Select the accepted saved or explicit `-Version` for the named endpoint; orchestrator enables Activity |
| Inventory | `-InputFile` actual Foundry-to-registry mapping; does not fabricate Studio records |
| Checkpoint | `-Stage D3 -InputFile state/pilot/orchestrator-deployment.json` |
| Restore | `-InputFile` actual captured checkpoint; retained active version required |

Deployment order: foundation if needed, immutable images, initialize identities, assign
actual scoped grants, pin source, create specialists, deploy/status guardrail, copy its
actual name/version into orchestrator config, then deploy/status core and fixture.
Initialize only needs tenant/project fields. Specialists does not require already-created
specialist IDs to bootstrap. Copy the approved source pin to **both** core service configs.
If a candidate is still creating, repeat **Status**, not Deploy. An existing endpoint is
kept pinned; deployment does not promote it. Route is a separate action after acceptance.

The assistant verifies capacity/workspace, six curated tables, complete ontology metadata,
actual connections and policy retrieval, selected-list grants, Studio confirmation and
knowledge, Teams publication/routing, and real permitted/denied identity checks in the UI.
Consent, licensing, successful service calls and governance evidence are not inferred
from a healthy container or generated specification.

## Events: pause for graphical work between stages

```powershell
.\scripts\Run-LiveTest.ps1 -Step DryRunEvents
.\scripts\Run-LiveTest.ps1 -Step PrimeEvents
# Finish and inspect the Eventhouse destination in the UI.
.\scripts\Run-LiveTest.ps1 -Step ReplayEvents
```

PrimeEvents and ReplayEvents ask for the connection string in a hidden prompt and the
actual entity name. The connection string stays in the process environment, is never
written to configuration/arguments, and is restored/cleared afterward. Every stage saves
its exact cohort and ready-to-use `verify-replay.kql` **before** sending. Priming, dry run
and full replay use separate IDs. If publishing fails, preserve that cohort and inspect
ingestion before deciding whether to retry; there is no automatic resend. Publisher
success is not an ingestion pass. After the real ten-event/four-breach KQL check, record
that full replay ID in orchestrator configuration.

## Live checks and controlled failures

```powershell
.\scripts\Run-LiveTest.ps1 -Step GuardrailChecks -Service guardrail
.\scripts\Run-LiveTest.ps1 -Step CoreCheck
.\scripts\Run-LiveTest.ps1 -Step FixtureChecks -Service fixture -FixtureState starter
```

Guardrail requests are constructed from the actual pinned curated tables. Executed
verdicts require SDK callback IDs and real audit receipts. A wrong-version input rejection
is recorded separately from an executed validation. CoreCheck downloads the private blob,
matches its returned hash and verifies the actual release path. Source audit, citations,
Teams and restricted-user checks still need inspection through their intended surfaces.

FaultChecks verifies a normal candidate, then creates **one new unpromoted** fault
version with the same isolated identity. It never calls Route. It saves `fault-state.json`.
If readiness is pending, resume the same candidate instead of redeploying:

```powershell
.\scripts\Run-LiveTest.ps1 -Step FaultChecks -InputFile state/pilot/runs/ACTUAL-RUN/fault-state.json
```

Use the actual printed directory. The resumed test checks saved tenant/source/mode,
readiness and expected Needs review after successful pre-gate steps. Timeout deliberately
skips the guardrail call; the other hooks alter a returned verdict. These are labeled
injections, not evidence of a real outage. Keep normal service configuration hooks disabled.

## Repair, evaluate and recover

Preserve the qualification bug until its learner repair activity. After reviewing and
committing that repair and related tests, run Offline with `-FixtureState repaired`,
build/deploy/status the new fixture image, then FixtureChecks with `-FixtureState repaired`.
FixtureEvaluation requires the actual normalized six-agent registry export. Never replace
it with a case study from another tenant or invented mappings/control flags.

Checkpoint captures runtime/configuration state; retain the corresponding actual Fabric,
Studio and SharePoint exports as Runtime describes. Restore selects the retained active
hosted version, returns its saved configuration, and requires fresh positive/negative
checks. It does not rewind writes, recreate deleted resources or restore tenant policy.
There is no cleanup/delete/reset/end-lab stage.

## Share the result

Each stage prints `state/pilot/runs/<run>/summary.json` and returns exit code 1 on failure.
Share that summary or paste the final visible result first. Logs are redacted as a
convenience, not a guarantee that every service error is safe to publish. Raw traces and
source exports stay private until reviewed. Nothing is uploaded or sent automatically.
Do not share passwords, tokens, Eventstream connection strings or unreviewed raw evidence.
