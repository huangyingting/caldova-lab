"""Run the real Caldova orchestrator once on this computer, with labeled local doubles.

The orchestrator, release gate, reason codes and trace are the production code in runtime/.
The specialists, guardrail and evidence store are local doubles built from the core CSVs,
so the output is a control-flow demonstration, never live or deployed evidence.

Examples:
    python scripts/run_local_decision.py
    python scripts/run_local_decision.py --fault wrong-version
"""
from __future__ import annotations

import argparse
import asyncio
import copy
import json
import logging
import sys
from pathlib import Path
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from runtime.adapters import verify_events  # noqa: E402
from runtime.contracts import DecisionRequest, fingerprint  # noqa: E402
from runtime.core import CoreSnapshot  # noqa: E402
from runtime.orchestrator import Orchestrator  # noqa: E402

QUESTION = 'For core launch LP001, can Caldova cover the launch requirement internally? If not, which suppliers should Peter consider?'


def load_events() -> dict:
    rows = json.loads((ROOT / 'Allfiles/L300-TW-Data/event-simulator/event_templates.json').read_text(encoding='utf-8'))
    for i, row in enumerate(rows, 1):
        row.pop('OffsetSeconds', None)
        row.update(EventID=f'SIM-1234abcd-{i:03d}', EventTime='2026-10-31T12:00:00Z', SourceSystem='CaldovaLabSimulator')
    return verify_events(rows, '1234abcd')


async def run(fault: str) -> dict:
    local = CoreSnapshot(ROOT / 'Allfiles/L300-TW-Data/data/core')
    snapshot = CoreSnapshot.from_records(local.tables)
    expected = snapshot.assess()
    verdict = {**snapshot.validate(expected), 'proposal_sha256': fingerprint(expected),
               'sdk_session_id': 'local-double', 'tool_call_id': 'local-double'}
    calls = []

    async def call(role, payload, **kwargs):
        calls.append(role)
        value = verdict if role == 'guardrail' else copy.deepcopy(expected)
        return {'value': value, 'receipt': {'agent_id': f'local-{role}', 'usage': None}, 'raw': {'mode': 'local'}}

    saved = {}

    async def save(run_id, record):
        saved.update(record)
        return {'blob': 'local-only', 'sha256': 'local-only'}

    cfg = SimpleNamespace(revision='local', runtime_identity_oid='local-runtime',
                          expected_source_version=snapshot.source_version, timeout_seconds=5, fault_mode=fault)
    runtime = Orchestrator(cfg, SimpleNamespace(load=lambda: _value(snapshot)),
                           SimpleNamespace(load=lambda: _value(load_events())),
                           SimpleNamespace(call=call), SimpleNamespace(save=save), mode='local')
    result = await runtime.run(DecisionRequest(question=QUESTION), 'local-learner')
    return {'result': result, 'trace': saved.get('trace', {}), 'calls': calls}


async def _value(value):
    return value


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--fault', choices=['none', 'timeout', 'missing-verdict', 'wrong-version'], default='none',
                        help='Inject one bounded guardrail fault (default: none)')
    args = parser.parse_args()
    logging.basicConfig(level=logging.WARNING, format='LOG %(levelname)s %(message)s')
    out = asyncio.run(run(args.fault))
    result = out['result']
    print('LOCAL DOUBLES: control-flow demonstration, not live or deployed evidence.')
    print(f"Fault injected : {args.fault}")
    print('Trace (runtime-owned, in execution order):')
    for step in out['trace'].get('steps', []):
        print(f"  {step['order']}. {step['name']:<22} {step['status']}")
    print(f"Status         : {result['status']}")
    print(f"Reason code    : {result['reason']}")
    print(f"Answer         : {result['summary']}")
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
