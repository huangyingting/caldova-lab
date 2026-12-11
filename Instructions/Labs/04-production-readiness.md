---
lab:
    title: 'Troubleshoot and validate the Caldova agent solution'
    description: 'Repair a qualification defect test first, diagnose integration failures from evidence, and make an auditable readiness decision.'
    level: 400
    duration: 90
    islab: true
---

# Exercise 04: Troubleshoot, validate and decide on readiness

## Scenario

The first build is not the finish line. Jordan must repair a deliberately faulty qualification filter without weakening the independent guardrail, diagnose integration failures from their evidence rather than by guesswork, and give Peter a release decision that separates what was proven from what still blocks production.

## Objectives

After you complete this exercise, you'll be able to:

- Reproduce a code defect, apply a reviewed correction and prove it with boundary tests.
- Use trace and access evidence to separate implementation faults from permission or protocol issues.
- Explain what a deterministic evaluation scorecard checks, and what it can't prove.
- Produce a release-readiness decision with explicit blockers and owners, and leave the environment in a known state.

## Duration

**Estimated time:** 90 minutes (75 minutes hands-on, 15 minutes coach-led discussion)

## Before you begin

Use the lab folder from Exercise 03, open in Visual Studio Code, with a PowerShell terminal at the lab folder. Everything runs on your computer.

The qualification tool uses an isolated test scenario (UK manufacturing, decision date 1 October 2026, launch window through 30 November 2026). Its supplier IDs look like `CMO-01` and never mix with the core profile's `CMO001`.

## Task 01: Repair the qualification filter

### Introduction

Jordan must tell a broken sourcing filter apart from a working safety control. The filter admits suppliers whose qualification has expired or has no expiry date; the independent guardrail correctly blocks their release. The guardrail rejection is the right behavior, not the defect to remove.

### Description

In this task, you'll reproduce the defect, review a GitHub Copilot correction, add boundary tests and prove that the repair changed the shortlist without touching the core profile. **Estimated time:** 40 minutes.

### Success criteria

- The two regression failures and the blocked shortlist are reproduced without changing evidence or policy.
- The repaired filter rejects missing, malformed and expired dates and accepts an expiry exactly on the last launch day.
- The shortlist becomes CMO-01 only, the guardrail passes, and the core LP001 decision is unchanged.

### Learning resource

- [Starter qualification module](../../Labfiles/04-caldova-agents/Python/qualification-tool/qualification.py)
- [Independent policy](../../Labfiles/04-caldova-agents/Python/qualification-tool/policy.py)

### Key tasks

#### Key task 01: Reproduce the defect

Use the frozen scenario dates, not today's date.

<details markdown="block">
<summary><strong>Expand this section to view the solution</strong></summary>

1. In the terminal, keep the path to the lab's Python in a variable, then move to the qualification tool:

    ```powershell
    $py = "$PWD\.venv\Scripts\python.exe"
    Set-Location .\Labfiles\04-caldova-agents\Python\qualification-tool
    New-Item -ItemType Directory -Force results | Out-Null
    ```

1. Run the baseline tests, then the regression tests:

    ```powershell
    & $py -m unittest discover -s tests -p test_baseline.py
    & $py -m unittest discover -s tests -p test_regression.py -v
    ```

    **Expected result:** the baseline ends with `Ran 9 tests` and `OK`. The regression tests fail twice:

    ```
    test_expired_qualification_is_rejected ... FAIL
    test_missing_qualification_expiry_is_rejected ... FAIL
    ...
    AssertionError: unexpectedly None
    ...
    Ran 2 tests in 0.001s

    FAILED (failures=2)
    ```

1. Generate the proposal and run the independent guardrail on it:

    ```powershell
    & $py capacity_tool.py --case external-support --output results\before-proposal.json
    & $py gxp_checks.py --proposal results\before-proposal.json --output results\before-guardrail.json
    $LASTEXITCODE
    ```

    **Expected result:** the proposal lists `"candidate_ids": ["CMO-02", "CMO-03", "CMO-01"]`. The guardrail prints `"passed": false` with these issues, and `$LASTEXITCODE` is `1`:

    ```
    "CMO-02: Qualification expires before the end of the launch window",
    "CMO-03: Qualification expiry is missing"
    ```

1. Open `qualification.py` and `policy.py` side by side. The filter checks that the status is `Approved` and stops there; `policy.py` also checks that the expiry date exists, is a valid date and lasts through 30 November 2026.

</details>

#### Key task 02: Apply a reviewed correction

Reuse the policy helper that is already tested, rather than writing a second date parser.

<details markdown="block">
<summary><strong>Expand this section to view the solution</strong></summary>

1. Open **GitHub Copilot Chat** and add `qualification.py`, `policy.py` and `tests\test_regression.py` to its context. Send this request:

    ```prompt
    Fix qualification_issue in qualification.py so it rejects missing, malformed and expired qualification expiry dates, by reusing the existing qualification_issue helper in policy.py. Keep the function signature and the required_through parameter. Don't change policy.py, gxp_checks.py, the source data or any test. Show the diff for review.
    ```

1. Review the proposed diff. Reject it if it compares against today's date, writes its own date parsing, or touches any file other than `qualification.py`. Compare it with the reference repair:

    ```python
    from datetime import date
    from policy import qualification_issue as check_qualification

    def qualification_issue(cmo: dict, required_through: date) -> str | None:
        return check_qualification(cmo, required_through)
    ```

1. Apply the reviewed change and save with **Ctrl+S**.
1. Create a new file `tests\test_expiry_boundaries.py` with this content, then save it:

    ```python
    import unittest
    from datetime import date
    from qualification import qualification_issue

    class ExpiryBoundaryTests(unittest.TestCase):
        def test_expiry_boundaries(self):
            for expiry, valid in [
                ("2026-11-30", True), ("2026-11-29", False),
                ("2026-10-31", False), ("2027-01-01", True),
                (None, False), ("", False), ("not-a-date", False),
                ("20261130", False), ("2026-02-30", False),
            ]:
                with self.subTest(expiry=expiry):
                    record = {"qualification_status": "Approved",
                              "qualification_expiry": expiry}
                    issue = qualification_issue(record, date(2026, 11, 30))
                    self.assertEqual(issue is None, valid)

    if __name__ == "__main__":
        unittest.main()
    ```

    The cases cover both sides of the last launch day, a missing date and three malformed ones.

1. Run every test of the tool, then the proposal and the guardrail again:

    ```powershell
    & $py -m unittest discover -s tests
    & $py capacity_tool.py --case external-support --output results\after-proposal.json
    & $py gxp_checks.py --proposal results\after-proposal.json --output results\after-guardrail.json
    $LASTEXITCODE
    ```

    **Expected result:** `Ran 20 tests` and `OK` (9 baseline, 8 evaluation, 2 regression, 1 boundary). The proposal lists `"candidate_ids": ["CMO-01"]` and now names CMO-02 and CMO-03 in its `issues`. The guardrail prints `"passed": true` with an empty `issues` list, and `$LASTEXITCODE` is `0`.

</details>

#### Key task 03: Prove the repair didn't change anything else

A local pass on one tool doesn't prove the rest of the solution is unaffected.

<details markdown="block">
<summary><strong>Expand this section to view the solution</strong></summary>

1. Go back to the lab folder and run the repository checks in the repaired state:

    ```powershell
    Set-Location ..\..\..\..
    & $py scripts\validate_repository.py --fixture-state repaired
    ```

    **Expected result:** the run ends with:

    ```
    OFFLINE CHECKS PASSED. Cloud deployment, hosted agents, Fabric, SharePoint, Teams,
    Agent 365, delegated access and end-to-end acceptance are NOT verified by this command.
    ```

    The check confirms that every other pinned file is unchanged and that the regression tests now pass instead of failing as expected for the starter.
1. Run the core decision again:

    ```powershell
    & $py scripts\run_local_decision.py
    ```

    **Expected result:** the same answer as in Exercise 03: gap 18,900 units, PL003, provisional suppliers CMO001, CMO002, CMO006. No `CMO-0x` fixture ID appears.
1. Write down in your incident log: the symptom, the root cause (the filter ignored expiry), the reviewed diff, the test results before and after, and the residual risk (a hosted deployment must still load the repaired module, which a local run can't prove).

</details>

Congratulations! You've fixed the cause of the defect, covered both sides of the date boundary and kept the independent guardrail and the core profile untouched.

## Task 02: Diagnose integration failures from evidence

### Introduction

In a deployed solution, a wrong or missing decision can come from protocol configuration, stale code, permissions or invalid evidence. Jordan must find the failing boundary before changing anything.

### Description

In this coach-led task, your team diagnoses two incidents from the evidence your coach shares, using the table below. **Estimated time:** 15 minutes.

### Success criteria

- For each incident, your team names the evidence it inspected, the cause and a bounded corrective action.
- No proposed action widens access, disables the guardrail or raises a threshold to hide the symptom.

### Key tasks

#### Key task 01: Pick the evidence before the fix

<details markdown="block">
<summary><strong>Expand this section to view the solution</strong></summary>

1. Your coach shares two incidents, each with a symptom, a trace excerpt and the deployed versions. Use this table to choose what to inspect first:

    | Symptom | Evidence to inspect | Corrective action |
    | --- | --- | --- |
    | HTTP 400 mentions Activity | Connected agent ID and protocol configuration | Apply the tested Activity enablement and retest the same connection |
    | Version-not-found HTTP 404 | Project, agent ID and version, published entry point | Restore the correct published ID, not a similarly named prompt agent |
    | Source access denied | Connection identity, source permission, audit event | Restore only the documented grant for that identity; never broaden tenant access |
    | Old shortlist after repair | Image digest, packaged module, selected revision | Deploy the reviewed artifact and confirm the next tool step uses it |
    | Duplicate event breaches | Replay scope, event IDs, ingestion retries | Restrict to one cohort and deduplicate; don't raise the threshold |
    | Guardrail timeout | Tool step, error type and retry policy | Restore the tool or the approved timeout; keep Needs review until a valid verdict exists |

1. For each incident, write: the symptom, the first evidence you checked and why, the cause, the corrective action and the retest you would run.
1. Discuss with your team: which incident from Exercise 03 (`guardrail-stale-source`, `guardrail-timeout`, `guardrail-missing-verdict`) maps to which row, and what your new reason code saves the on-call team.

</details>

Congratulations! You've practiced diagnosing from evidence instead of resetting configuration.

## Task 03: Understand the evaluation scorecard

### Introduction

Before any release, the solution's exported results are scored against a fixed rubric. Jordan needs to know exactly what that rubric checks and what it can't see.

### Description

In this task, you'll run the evaluator's own tests and read the eight criteria it applies to each case. **Estimated time:** 10 minutes.

### Success criteria

- The evaluator tests pass.
- You can name the eight criteria and one thing a perfect score doesn't prove.

### Key tasks

#### Key task 01: Read the rubric

<details markdown="block">
<summary><strong>Expand this section to view the solution</strong></summary>

1. Run the evaluator tests:

    ```powershell
    Set-Location .\Labfiles\04-caldova-agents\Python\qualification-tool
    & $py -m unittest discover -s tests -p test_evaluation.py -v
    ```

    **Expected result:** 8 tests, each `ok`, then `Ran 8 tests` and `OK`.
1. Open `evaluate.py` and find the `score` function. It returns eight criteria per case; three cases make the 24 checks:

    | Criterion | Passes when |
    |---|---|
    | `capacity_position` | Internal and remaining units are exact integers, or explicit nulls for a conflict |
    | `cmo_qualification` | The eligible supplier IDs match the expected list |
    | `conflicting_data` | The status matches and a conflict lists its gaps |
    | `decision_separation` | Facts and assumptions are kept apart |
    | `evidence` | Every claim cites evidence IDs that include the expected ones |
    | `compliance` | The guardrail ran under POL-01 with the expected verdict, before the final answer |
    | `next_action` | A next action is stated |
    | `governance` | Every agent in the trace is registered, owned and not blocked, and the blocked agent wasn't called |

1. Open `test_no_citations_fail` and `test_missing_guardrail_fails` in `tests\test_evaluation.py` and read what makes them fail.
1. Write one sentence: why can't a perfect 24-of-24 score, on its own, prove that the agents really ran? (Expected: the evaluator scores exported records; a fabricated export could pass the same structural checks, so the score must be read together with the real traces and source-access logs.)
1. Return to the lab folder:

    ```powershell
    Set-Location ..\..\..\..
    ```

</details>

## Task 04: Record readiness and clean up

### Introduction

Peter needs both the provisional recommendation and the evidence that still prevents a production release. Jordan must leave the environment in a known state.

### Description

In this task, you'll complete the release-readiness record from your own evidence, write the summary for Peter and pause what costs money. **Estimated time:** 20 minutes.

### Success criteria

- Every release gate has a status and, where unresolved, an owner.
- The decision is **Not approved for customer production release**, with named blockers.
- The Fabric capacity is paused.

### Key tasks

#### Key task 01: Make the readiness decision

A completed workshop and an approved production release are different conclusions.

<details markdown="block">
<summary><strong>Expand this section to view the solution</strong></summary>

1. Complete this table from your own evidence. Use **Passed**, **Failed**, **Blocked** or **Not run**, and name an owner for every row that isn't Passed.

    | Gate | Required evidence | Your status |
    | --- | --- | --- |
    | Core correctness | LP001 gap 18,900, PL003, eight delayed batches, supplier order CMO001, CMO002, CMO006 | |
    | Runtime safety | Independent verdict before every final answer; safe withheld paths with reason codes | |
    | Deployment | Reviewed revision deployed, runtime identity, authenticated smoke test, rollback | |
    | Access and actions | Procurement source boundary, group restriction, idempotent follow-up receipt | |
    | Repair and evaluation | Local repair and boundary tests, remote repair, 24-check scorecard from real exports | |
    | Customer readiness | Quality and approval owners, expiry and transfer evidence, regional data-flow approval, retention | |

    **Expected result:** core correctness, runtime safety and the local repair are Passed (Exercises 01, 03 and this exercise). Access and actions are Passed for the follow-up receipt you tested in Exercise 02; the out-of-group test is Not run by you (your coach demonstrated it). Deployment, the remote repair and the scorecard are **Not run**, because nothing was deployed. Customer readiness is **Blocked**: the supplier expiry and transfer evidence is missing in the source data, with the quality lead as owner.
1. Record the decision: **Not approved for customer production release**. Name each blocker and its owner. Don't claim that a passed guardrail or an evaluator score establishes GxP, EU GMP Annex 11 or 21 CFR Part 11 compliance.

</details>

#### Key task 02: Explain the outcome to Peter

<details markdown="block">
<summary><strong>Expand this section to view the solution</strong></summary>

1. Write five lines for Peter:
    - The core data shows an 18,900-unit gap at PL003 and three provisional external suppliers, in order.
    - Every answer passes an independent check before Peter sees it, and is withheld with a clear reason when it doesn't.
    - One defect (the qualification filter) was found, fixed test first and proven without weakening the check.
    - Before production: missing supplier evidence, a real deployment with traces, and named approval owners.
    - The recommendation stays advisory: quality and procurement make the decision.
1. Don't claim time savings or return on investment without a measured customer baseline.

</details>

#### Key task 03: Leave the environment in a known state

<details markdown="block">
<summary><strong>Expand this section to view the solution</strong></summary>

1. Keep your evidence: the test outputs, your two diffs (Exercise 03 and this exercise), the readiness table and the summary. Exclude any secret or connection string.
1. Pause the Fabric capacity so it stops costing money. In the lab folder, run the following command. Replace `<capacity-name>` with the name shown in your Exercise 0 setup summary.

    ```powershell
    powershell -ExecutionPolicy Bypass -File .\setup\Set-CaldovaCapacity.ps1 -Pause -CapacityName "<capacity-name>"
    ```

    Resume it with `-Resume` if you continue later.
1. Clear the simulator credential variables from Exercise 01 in any terminal that still has them. These commands don't display the values:

    ```powershell
    Remove-Item Env:\EVENTSTREAM_CONNECTION_STRING -ErrorAction SilentlyContinue
    Remove-Item Env:\EVENTSTREAM_ENTITY_NAME -ErrorAction SilentlyContinue
    ```

1. Keep the workspace, the SharePoint site and the Procurement Desk agent unless your coach tells you otherwise: they hold your evidence.

</details>

Congratulations! You've repaired and proven a defect, diagnosed from evidence, and made a readiness decision that separates training acceptance from an approved production release.

## Summary

You practiced core-data grounding, a fail-closed release gate, test-first changes with reviewed AI diffs, defect repair without weakening independent controls, evidence-based diagnosis and an auditable readiness decision.
