---
title: "L400: Deliver real impact with Agents"
permalink: index.html
layout: home
---

# L400: Deliver real impact with Agents

> **Getting started:** Complete [Exercise 0](Instructions/Labs/00-prerequisites.md), then work through Exercises 1–4 in order.

Caldova needs a defensible response to a 7% launch-capacity gap. Peter, the chief operating officer (COO), needs a recommendation backed by manufacturing evidence. Alex in procurement needs supplier and request-for-proposal (RFP) tracking without unrestricted manufacturing access. Jordan, the platform engineer, must diagnose and repair faults in the agent runtime and assess its readiness for production.

You act as Jordan. You curate data, replay operational events, and build a procurement entry point in your training tenant. In Exercises 3 and 4, you review tool scopes, change the runtime and repair a qualification defect on your workstation. The coach walks through the hosted Foundry and Teams integration.

**Level:** 400. **Estimated working time:** 360 minutes (six hours), excluding breaks and provider provisioning. The time boxes are authoring estimates and require a pilot delivery.

## Outcomes

After you complete the workshop, you'll be able to:

- Build a scoped procurement agent and implement a test-first change to the decision runtime.
- Diagnose implementation faults, validate repairs locally, and identify the evidence still needed for a production release.

## Architecture

The hosted architecture covered in the coach walkthrough follows this interaction path.

```text
Teams -> Caldova Procurement Desk (Copilot Studio)
      -> Capacity Decision Orchestrator (Microsoft Foundry)
         -> Current Capacity -> CMO Analysis when a gap remains
         -> COO Recommendation draft -> Compliance Guardrail
         -> approved decision-support summary or Needs review
```

Fabric IQ supplies governed operational context from curated core data and the ontology. The event simulator supplies explicitly synthetic signals through an Eventstream and Eventhouse. Foundry IQ supplies approved policy context. SharePoint supplies procurement knowledge and an append-only follow-up action. These sources aren't interchangeable. The runtime retrieves approved policy through Azure AI Search; a separate Foundry IQ knowledge-base connection requires its own configuration.

The Foundry team has five logical agents: one orchestrator and four specialists. Together with Procurement Desk, there are six. The guardrail uses a provider-supplied GitHub Copilot SDK harness and a deterministic tool. Separately, GitHub Copilot in VS Code assists with code changes. Agent 365 supplies inventory and administration, not workflow execution.

## Prerequisites

To complete this workshop, you need:

- Experience with Python, source control, Azure identities, basic Fabric queries, and agent tools. You don't need to design the architecture during the exercise.
- An isolated, provider-approved Fabric workspace and capacity, Lakehouse and Eventhouse creation rights, Eventstream authoring, and access to the supported Fabric IQ ontology integration.
- A training Microsoft 365 tenant with Copilot Studio authoring, SharePoint procurement access, the prepared follow-up flow, and Teams publication rights.
- VS Code, Git and Python 3.12 for the supplied source and pinned dependencies. GitHub Copilot can propose the code edits, and the exercises include reference changes.
- A working copy of this repository at the assigned tested revision. See [tenant and workstation setup](Instructions/Setup.md).

The coach uses the [hosted runtime guide](Instructions/Runtime.md) for Foundry project, model, connection and deployment requirements.

> **Note:** Fabric IQ, hosted-agent integrations, the Foundry connection in Copilot Studio, and some evaluation surfaces are preview or actively developed features. Verify availability and supported versions before delivery. Passing this training exercise is not a production certification.

## Keep the two data profiles separate

The customer case study describes a UK-residency requirement. The supplied core dataset includes plants outside the UK and uses a different launch date and capacity model from the original lab fixture. Treat these differences as explicit constraints, not errors to silently overwrite.

| Property | Main operational solution: `core` | Isolated repair harness: `qualification-fixture` |
| --- | --- | --- |
| Source | Six CSVs in `Allfiles/L300-TW-Data/data/core` | `Labfiles/04-caldova-agents/data/scenario.json` |
| Launch | LP001, product P101, November 26, 2026 | November 30, 2026; decision clock October 1, 2026 |
| Capacity model | Target 270,000; qualified 251,100; authoritative gap 18,900 | Required additional 7,000; internal 4,500; remaining 2,500 |
| Plant and supplier IDs | PL001 through PL003; CMO001, CMO002, CMO006 | CAP-01 through CAP-03; CMO-01 through CMO-06 |
| Supplier decision | Core eligibility rules and score order; provisional human review | Strict qualification expiry through launch under POL-01 |
| Event clock | Replay-time UTC, explicitly simulated | Frozen fixture dates; no event replay |

Never map `CMO001` to `CMO-01` or apply the fixture's 24-check evaluator to a core decision. The core files have no certification-expiry field or complete transfer approval evidence. A current-status label does not establish qualification through launch. Keep final procurement approval and actual launch readiness pending quality review.

## Acceptance criteria

| Requirement | Evidence required before you mark it complete |
| --- | --- |
| Correct core decision | LP001 gap 18,900; binding plant PL003; eight delayed batches; eligible order CMO001, CMO002, CMO006 under the documented core rules |
| Correct streaming interpretation | One replay has 10 unique events and four strict threshold breaches; no modification to the authoritative launch gap |
| Scoped business interaction | Procurement citations, a real follow-up receipt, idempotent retry, denied restricted-source access, and training-group-only activation |
| Runtime safety | Local trace showing the decision and release-check order, plus withheld decisions with fixed reason codes for the tested faults |
| Corrective action | Reproduced qualification bug, reviewed repair, passing boundary tests, and an unchanged core decision |
| Production-readiness decision | Completed readiness table with local and coach walkthrough evidence, unresolved release gates, and their owners |

## Record evidence safely

Keep workshop evidence outside Git in the provider-approved store. Save your test outputs, reviewed diffs, incident notes, and readiness decision. Record real run IDs, UTC timestamps, and actual identity mappings when available. Never copy credentials, connection strings, raw restricted records, or invented trace metadata into the evidence pack.

A requirement is **Passed** only with the requested evidence. Use **Failed**, **Blocked**, or **Not run** otherwise. An expected safe rejection can pass a safety test, but it doesn't turn an incorrect implementation into a successful deployment. Preserve the original [110-minute exercise](https://github.com/MicrosoftLearning/caip/blob/ad7f3e8361df2f7b44977221461f6c90718b7209/Instructions/Exercises/04-caldova-governed-agents.md) as a separate exercise.

## Exercises
<hr>

{% assign labs = site.pages | where_exp:"page", "page.url contains '/Instructions/Labs'" %}
{% for activity in labs  %}
{% if activity.lab.title %}
### [{{ activity.lab.title }}]({{ site.github.url }}{{ activity.url }})


{% if activity.lab.level %}**Level**: {{activity.lab.level}} \| {% endif %}{% if activity.lab.duration %}**Duration**: {{activity.lab.duration}}{% endif %}

{% if activity.lab.description %}
*{{activity.lab.description}}*
{% endif %}
<hr>
{% endif %}
{% endfor %}
