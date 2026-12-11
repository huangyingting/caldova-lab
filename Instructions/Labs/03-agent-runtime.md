---
lab:
    title: 'Review and change the Caldova decision team'
    description: 'Review scoped specialist tools, change the release gate test first, and prove the fail-closed behavior locally.'
    level: 400
    duration: 95
    islab: true
---

# Exercise 03: Review and change the Caldova decision team

## Scenario

Peter needs the same capacity answer whichever interface starts the request, and Jordan needs to trust that no answer leaves the system without passing the independent release check. The decision team is already implemented in the lab repository: five logical agents, a code-owned orchestrator and a release gate. In this exercise you review what each agent is allowed to do, make one real change to the release gate with its test written first, and prove on your own computer that every failure path withholds the decision.

## Objectives

After you complete this exercise, you'll be able to:

- Review specialist agents against their scoped operational and policy tools.
- Change conditional orchestration and its fail-closed release gate, test first, with a reviewed GitHub Copilot diff.
- Prove the release order and every withheld path from the runtime-owned trace, and explain what a hosted deployment adds.

## Duration

**Estimated time:** 95 minutes (75 minutes hands-on, 20 minutes coach walkthrough)

## Before you begin

You need the lab folder and the Python environment that Exercise 0 created. Everything in this exercise runs on your computer: no sign-in, no Azure resources and no cost.

1. Open **Visual Studio Code**, select **File > Open Folder** and open the lab folder (the folder that contains `Start-CaldovaSetup.cmd`). If Visual Studio Code asks whether you trust the authors of the files, select **Yes, I trust the authors**.
1. Open a terminal with **Terminal > New Terminal**. It opens PowerShell in the lab folder.
1. Check that the environment works. Every command in this exercise uses the Python inside the lab folder, so you don't need to activate anything.

    ```powershell
    .\.venv\Scripts\python.exe -m unittest discover -s tests
    ```

    The last lines must read:

    ```
    Ran 107 tests in 0.7s

    OK
    ```

    The time varies. Lines starting with `Decision withheld` are expected log output from the failure-path tests.

| Part of the decision team | Where it lives in the repository |
|---|---|
| Orchestrator and release gate | `runtime/orchestrator.py` |
| Specialist definitions and their tools | `scripts/runtime_admin.py`, function `specialist_definitions` |
| Independent release check (Copilot SDK session with one bound validator) | `runtime/guardrail.py` |
| Core assessment and validation | `runtime/core.py` |
| Runtime-owned trace | `runtime/trace.py` |
| Tests | `tests/` |

## Task 01: Review scoped specialist tools

### Introduction

A helpful agent with a broad tool surface is an execution risk. Each specialist should have the data and policy tools its role needs, and nothing that lets it approve spend, write records or pick its own data profile.

### Description

In this task, you'll read the tool scope of each agent in code, run the tests that pin the core quantities and supplier order, and check where the release verdict comes from. **Estimated time:** 25 minutes.

### Success criteria

- You can name the tools, sources and write access of each of the five agents from the code.
- The 15 core tests pass and you can point to the test that blocks a recommendation from approving spend.
- You can show that the release verdict comes from an executed validator, not from model text.

### Learning resource

- [Core-profile configuration and result contract](../../Labfiles/04-caldova-agents/l400-core-agent-instructions.md)

### Key tasks

#### Key task 01: Map each agent to its tools

The tool list is configuration, not something a user can change in a prompt.

<details markdown="block">
<summary><strong>Expand this section to view the solution</strong></summary>

1. In Visual Studio Code, press **Ctrl+P**, type `runtime_admin.py` and press **Enter**. Press **Ctrl+F** and search for `def specialist_definitions`.
1. Read the `rules` for the core profile and the loop that adds `tools`. Note which roles get the Fabric IQ tool (`caldova-core`) and which role also gets the Azure AI Search policy index.
1. Open `runtime/orchestrator.py` and `runtime/guardrail.py`. Note which component calls which, and where anything is written.
1. Complete this table in your notes, then compare it with the expected result.

    | Agent | Tools and sources | Can it write? |
    |---|---|---|
    | Current Capacity | | |
    | CMO Analysis | | |
    | COO Recommendation | | |
    | Compliance Guardrail | | |
    | Orchestrator | | |

    **Expected result:**

    | Agent | Tools and sources | Can it write? |
    |---|---|---|
    | Current Capacity | Fabric IQ `caldova-core`, read only | No |
    | CMO Analysis | Fabric IQ `caldova-core` and the policy index (Azure AI Search, top 3) | No |
    | COO Recommendation | No tools. It receives the trusted contract and the specialist findings | No |
    | Compliance Guardrail | One argument-free validator in a Copilot SDK session. Every other permission request is rejected | No |
    | Orchestrator | Code, not a model. Calls the others in a fixed order | Only the evidence record |

</details>

#### Key task 02: Run the core contract tests

A recommendation must reproduce the trusted numbers and must not grow new powers.

<details markdown="block">
<summary><strong>Expand this section to view the solution</strong></summary>

1. In the terminal, run the core tests:

    ```powershell
    .\.venv\Scripts\python.exe -m unittest discover -s tests -p "test_core.py" -v
    ```

    **Expected result:** 15 tests, each ending in `ok`, then:

    ```
    Ran 15 tests in 0.034s

    OK
    ```

1. In the output, find these two tests and open them in `tests/test_core.py` (press **Ctrl+F** and search for the name):
    - `test_tampered_quantities_rejected`: a draft that changes the 18,900-unit gap fails validation.
    - `test_no_extra_model_claims_or_approval`: a draft that adds its own claims or an approval fails validation.
1. Answer for yourself: if the COO Recommendation model wrote "Approved: award to CMO006", which check stops it, and in which file is that check?

    **Expected result:** `snapshot.validate` in `runtime/core.py` rejects any extra claim or approval, and the orchestrator calls it before the release check.

</details>

#### Key task 03: Check where the release verdict comes from

A model saying `passed=true` isn't proof that the validator ran.

<details markdown="block">
<summary><strong>Expand this section to view the solution</strong></summary>

1. Open `runtime/guardrail.py`. Find `sdk_validate` and read how the validator is registered: one tool, no arguments, `skip_permission=True` for that tool only, and `deny_permission` for everything else.
1. Find the check at the end of the function that requires exactly one recorded call with a `tool_call_id` and an `sdk_session_id`.
1. Run the guardrail tests:

    ```powershell
    .\.venv\Scripts\python.exe -m unittest discover -s tests -p "test_guardrail_fixture.py" -v
    ```

    **Expected result:**

    ```
    test_repaired_and_internal_and_conflict_paths ... ok
    test_starter_is_rejected_by_independent_policy ... ok
    test_core_guardrail_re_reads_its_own_source ... ok
    test_model_cannot_author_a_verdict_without_executing_the_tool ... ok
    test_registered_sdk_handler_recomputes_and_carries_actual_callback_ids ... ok

    Ran 5 tests in 0.028s

    OK
    ```

    The test names are shortened here; your output also shows the class name after each one.

1. Open `test_model_cannot_author_a_verdict_without_executing_the_tool` and read what it proves: a session that only answers in text, without calling the tool, produces no verdict.

</details>

Congratulations! You've confirmed from code and tests that each specialist has a narrow tool surface and that the release verdict is tool-derived.

## Task 02: Change the release gate, test first

### Introduction

When the release check fails, the orchestrator withholds the decision and returns one fixed reason code, never the error text. Today a verdict that ran against an old source version gets the same code, `guardrail-mismatch`, as a verdict for a tampered draft or the wrong profile. Jordan's on-call team needs to tell these apart: a stale source is a data-refresh problem, a tampered draft is a security problem.

### Description

In this task, you'll see the current behavior, write the test for the new reason code `guardrail-stale-source` first, have GitHub Copilot propose the change, review the diff and prove it. **Estimated time:** 35 minutes.

### Success criteria

- Before the change, the new test cases fail for the right reason.
- After the change, all 107 tests pass and a stale source version returns `guardrail-stale-source`.
- No path releases a decision without a valid verdict, and the reason text contains no source data.

### Key tasks

#### Key task 01: See the current behavior

Run the real orchestrator once on your computer before you change it.

<details markdown="block">
<summary><strong>Expand this section to view the solution</strong></summary>

1. Run one normal decision. The script uses the production orchestrator from `runtime/` with local stand-ins for the specialists, the guardrail and the evidence store, built from the core CSV files.

    ```powershell
    .\.venv\Scripts\python.exe scripts\run_local_decision.py
    ```

    **Expected result:**

    ```
    LOCAL DOUBLES: control-flow demonstration, not live or deployed evidence.
    Fault injected : none
    Trace (runtime-owned, in execution order):
      1. ReadCoreSnapshot       succeeded
      2. ReadOperationalReplay  succeeded
      3. CurrentCapacity        succeeded
      4. CMOAnalysis            succeeded
      5. COORecommendation      succeeded
      6. ComplianceGuardrail    succeeded
    Status         : Ready for review
    Reason code    : None
    Answer         : LP001: target 270,000 units; qualified 251,100 units; authoritative gap 18,900 units; binding plant PL003; 8 delayed batches. Provisional suppliers, in order: CMO001, CMO002, CMO006. ...
    ```

1. Now inject a verdict that ran against an old source version:

    ```powershell
    .\.venv\Scripts\python.exe scripts\run_local_decision.py --fault wrong-version
    ```

    **Expected result:** `Status: Needs review` and `Reason code: guardrail-mismatch`. The decision is withheld, which is correct, but the reason code doesn't say why.

</details>

#### Key task 02: Write the test first

The test states the behavior you want before any production code changes.

<details markdown="block">
<summary><strong>Expand this section to view the solution</strong></summary>

1. Open `tests/test_runtime.py` and search for `test_withheld_decision_has_safe_reason_code_and_log`. It runs a list of `cases`, each a reason code and a way to cause it, and checks the status, the reason, the fixed text, the log line and that no secret detail leaks.
1. Replace this line:

    ```python
                ('guardrail-mismatch', lambda: self.verdict.update(source_version='stale')),
    ```

    with these three lines (keep the indentation):

    ```python
                ('guardrail-stale-source', lambda: self.verdict.update(source_version='stale')),
                ('guardrail-stale-source', lambda: setattr(self.cfg, 'fault_mode', 'wrong-version')),
                ('guardrail-mismatch', lambda: self.verdict.update(profile='qualification-fixture')),
    ```

    The first two cases expect the new code for a stale source version, whether the guardrail returns it or the fault hook injects it. The third keeps a real mismatch (wrong profile) on `guardrail-mismatch`.
1. Save with **Ctrl+S** and run the runtime tests:

    ```powershell
    .\.venv\Scripts\python.exe -m unittest discover -s tests -p "test_runtime.py"
    ```

    **Expected result:** two failures, both for the new code:

    ```
    FAIL: test_withheld_decision_has_safe_reason_code_and_log (...) (reason='guardrail-stale-source')
    AssertionError: 'guardrail-mismatch' != 'guardrail-stale-source'
    ...
    Ran 17 tests in 0.642s

    FAILED (failures=2)
    ```

    If anything else fails, undo your edit and repeat it: the starting code must pass every other test.

</details>

#### Key task 03: Make the change with a reviewed GitHub Copilot diff

Copilot proposes; you decide what goes in.

<details markdown="block">
<summary><strong>Expand this section to view the solution</strong></summary>

1. Open `runtime/orchestrator.py`. Open **GitHub Copilot Chat** and add `runtime/orchestrator.py` and `tests/test_runtime.py` to its context. Send this request:

    ```prompt
    In runtime/orchestrator.py, add a withheld reason code 'guardrail-stale-source' for a verdict that ran but whose source_version differs from the configured expected_source_version. Add it to REASONS with a fixed, user-safe text, and remove "source version" from the text of 'guardrail-mismatch'. In withheld_reason, check it after 'guardrail-rejected' and before the final 'guardrail-mismatch', and pass self.cfg.expected_source_version from run(). Don't change the release condition, the call order, the fault hooks or any other reason code. Show the diff for review.
    ```

1. Review the proposed diff against this checklist before you accept it:
    - The release condition (`valid = ...`) is unchanged, so a stale version still can't release.
    - The new check comes after `guardrail-rejected`: a verdict that failed is reported as rejected, whatever its version.
    - The reason text is fixed and contains no source version, table or error detail.
    - No other reason code, fault hook or call order changed.
1. Compare it with the reference change. Your diff can differ in wording but must do the same:

    ```diff
         'guardrail-rejected': 'The independent release check rejected the draft.',
    -    'guardrail-mismatch': 'The release verdict did not match the profile, policy, source version or draft.',
    +    'guardrail-stale-source': 'The release check ran against a different source version than the trusted snapshot.',
    +    'guardrail-mismatch': 'The release verdict did not match the profile, policy or draft.',

    -def withheld_reason(retained: dict, verdict) -> str:
    +def withheld_reason(retained: dict, verdict, expected_source_version=None) -> str:

         if verdict.get('ran') is True and verdict.get('passed') is False:
             return 'guardrail-rejected'
    +    if expected_source_version and verdict.get('source_version') != expected_source_version:
    +        return 'guardrail-stale-source'
         return 'guardrail-mismatch'

    -        reason = None if status == 'Ready for review' else withheld_reason(retained, verdict)
    +        reason = None if status == 'Ready for review' else withheld_reason(retained, verdict, self.cfg.expected_source_version)
    ```

1. Apply the reviewed change and save with **Ctrl+S**. Run every test:

    ```powershell
    .\.venv\Scripts\python.exe -m unittest discover -s tests
    ```

    **Expected result:**

    ```
    Ran 107 tests in 0.9s

    OK
    ```

1. Run the injected fault again:

    ```powershell
    .\.venv\Scripts\python.exe scripts\run_local_decision.py --fault wrong-version
    ```

    **Expected result:**

    ```
    Status         : Needs review
    Reason code    : guardrail-stale-source
    Answer         : Decision withheld (guardrail-stale-source): The release check ran against a different source version than the trusted snapshot. Escalate to the data owner for review.
    ```

1. In Visual Studio Code, open **Source Control** (**Ctrl+Shift+G**) and review your two changed files once more. This diff is part of your evidence for Exercise 04.

</details>

Congratulations! You've changed the release gate in executable code, with the test written first and the AI-proposed diff reviewed against explicit rules.

## Task 03: Prove the failure paths and the deployment boundary

### Introduction

A safe release gate is proven by its failures, not by its happy path. And a local proof is not a deployed proof: you need to know which claims your evidence supports.

### Description

In this task, you'll run every injected fault, map each reason code to the test that produces it, and follow the coach through what a hosted deployment proves in addition. **Estimated time:** 15 minutes hands-on, 20 minutes coach walkthrough.

### Success criteria

- Each injected fault returns **Needs review** with its own reason code and the trace shows where it stopped.
- Every reason code is mapped to a test.
- You can name three claims your local evidence does not support.

### Key tasks

#### Key task 01: Run every injected fault

<details markdown="block">
<summary><strong>Expand this section to view the solution</strong></summary>

1. Run the two remaining faults:

    ```powershell
    .\.venv\Scripts\python.exe scripts\run_local_decision.py --fault timeout
    .\.venv\Scripts\python.exe scripts\run_local_decision.py --fault missing-verdict
    ```

    **Expected result:**

    | Fault | Status | Reason code | Last trace step |
    |---|---|---|---|
    | `timeout` | Needs review | `guardrail-timeout` | 5. COORecommendation (the guardrail never completed) |
    | `missing-verdict` | Needs review | `guardrail-missing-verdict` | 6. ComplianceGuardrail |
    | `wrong-version` | Needs review | `guardrail-stale-source` | 6. ComplianceGuardrail |

1. Notice that in every case the answer contains no quantities or supplier IDs: a withheld decision never leaks the unchecked draft.
1. Map each reason code in `REASONS` to the test that produces it. Search `tests/test_runtime.py` for each code.

    **Expected result:**

    | Reason code | Produced by |
    |---|---|
    | `source-or-specialist-conflict` | `test_withheld_decision_has_safe_reason_code_and_log`, `test_source_failure_still_attempts_guardrail` |
    | `guardrail-rejected` | `test_withheld_decision_has_safe_reason_code_and_log` |
    | `guardrail-stale-source` | `test_withheld_decision_has_safe_reason_code_and_log` (your two new cases) |
    | `guardrail-mismatch` | `test_withheld_decision_has_safe_reason_code_and_log` (wrong profile) |
    | `guardrail-missing-verdict` | `test_withheld_decision_has_safe_reason_code_and_log` |
    | `guardrail-timeout` | `test_withheld_decision_has_safe_reason_code_and_log` |
    | `evidence-store-unavailable` | `test_evidence_outage_reports_reason` |
    | `pre-guardrail-timeout`, `pre-guardrail-error`, `guardrail-unavailable` | No dedicated test. Record them as a coverage gap for Exercise 04 |

</details>

#### Key task 02: Coach walkthrough: what a hosted deployment adds

Your coach walks through how the same code runs as a hosted agent in Microsoft Foundry and is reached from Procurement Desk in Teams. Follow along and note the answers.

<details markdown="block">
<summary><strong>Expand this section to view the solution</strong></summary>

1. Follow the walkthrough of `deploy/foundry.bicep`, `scripts/Build-Runtime.ps1` and `scripts/runtime_admin.py` (`deploy`, `invoke`, `export`): an immutable image per revision, a managed runtime identity, and the specialists created as pinned Foundry agent versions.
1. Follow how Procurement Desk reaches the orchestrator: **Agents > Add an agent > Microsoft Foundry** in Copilot Studio, the deployed orchestrator's agent ID, and the Activity protocol that the Teams publishing flow configures.
1. Discuss with your team, then write one line each:
    - Which three claims can't your local run support? (Expected: the real Fabric IQ and policy-index reads, a real Copilot SDK session and tool call ID, and the deployed revision reached from Teams under a user identity.)
    - Why does the orchestrator set `live_verified` only when it runs in `cloud` mode (last `return` in `runtime/orchestrator.py`), and why does the local script print `LOCAL DOUBLES`?
    - If the deployed answer differs from your local run, which three things do you check before touching a prompt? (Expected: the image digest, the selected revision, and the source version.)

</details>

Congratulations! You've proven the release order and every withheld path from runtime-owned evidence, and you can separate what a local proof shows from what a hosted deployment adds.
