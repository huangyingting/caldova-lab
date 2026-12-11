"""One-time, pinned shared-asset import for the development branch.

Only reads public Git repositories. Never runs imported setup/deployment scripts.
Refuses to overwrite locally modified assets. Records original and imported hashes.
"""
from __future__ import annotations
import hashlib
import json
import os
import re
import subprocess
import tempfile
from pathlib import Path, PurePosixPath
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parents[1]
LOCK = ROOT / 'tools/shared-assets.lock.json'
SOURCES = [
    ('MicrosoftLearning/caip', 'ad7f3e8361df2f7b44977221461f6c90718b7209',
     ['Allfiles/L300-TW-Data', 'Labfiles/04-caldova-agents', 'LICENSE']),
    ('hopero929/caip', '8114fb65756ed442c0f470434e2b7ec2ad686cad',
     ['Labfiles/04-caldova-agents/l400-core-agent-instructions.md',
      'Labfiles/04-caldova-agents/l400-provider-readiness.md', 'LICENSE']),
]


def git(*args: str, cwd: Path = ROOT) -> bytes:
    return subprocess.run(['git', *args], cwd=cwd, check=True, stdout=subprocess.PIPE,
        stderr=subprocess.PIPE, timeout=180,
        env={**os.environ, 'GIT_TERMINAL_PROMPT': '0'}).stdout


def digest(raw: bytes) -> str:
    return hashlib.sha256(raw).hexdigest()


def safe_path(path: str) -> Path:
    parts = PurePosixPath(path)
    if parts.is_absolute() or '..' in parts.parts or not parts.parts or '\\' in path:
        raise ValueError(f'Unsafe repository path: {path}')
    target = ROOT / path
    if not target.resolve().is_relative_to(ROOT.resolve()) or target.is_symlink():
        raise ValueError(f'Unsafe destination: {path}')
    return target


def normalize_markdown(text: str, source_path: str, repo: str, commit: str) -> str:
    # Imported package documentation may link to the separate L300 source lab.
    text = text.replace('../../Instructions/Exercises/caldova-l400/index.md', '../../index.md')
    if source_path.endswith('l400-provider-readiness.md'):
        text = text.replace('# Caldova L400 provider readiness and delivery contract',
            '# Caldova L400 BYOS readiness and delivery contract')
        text = text.replace('Give each learner a private handout with actual values, not placeholders:',
            'Record actual values in the local BYOS environment record; never commit it:')
        text = text.replace('The provider must deliver editable, tested source code',
            'The repository implementation must deliver editable, tested source code')
        text = text.replace('Provision shared infrastructure before the workshop,',
            'Complete and validate the BYOS setup before the timed workshop,')
        text = text.replace('## Required handout', '## Required local environment record')
        text = text.replace('Provider recovery state', 'Required recovery state (not an existing checkpoint)')
        text = text.replace('## Scope and source authority',
            '> **Development status:** See [BYOS setup](../../Instructions/Setup.md) and '
            '[implementation status](../../docs/IMPLEMENTATION-STATUS.md). The local core tools '
            'and shared assets are supplied; hosted adapters, tenant setup and D0-D4 cloud '
            'recovery have not yet been implemented and live-validated. This contract does not '
            'claim they exist. The term provider in retained source text means the setup '
            'implementation, not a Skillable hosting dependency.\n\n## Scope and source authority')
    # Only the historical L300 guide needs external navigation. Existing local assets stay local.
    text = text.replace('../../Instructions/Exercises/04-caldova-governed-agents.md',
        'https://github.com/MicrosoftLearning/caip/blob/'
        'ad7f3e8361df2f7b44977221461f6c90718b7209/Instructions/Exercises/04-caldova-governed-agents.md')
    return text


def patch_l400_instructions() -> None:
    marker = '**BYOS development copy:**'
    for file in (ROOT / 'Instructions/Labs').glob('*.md'):
        text = file.read_text(encoding='utf-8')
        text = text.replace('../../../../Allfiles/', '../../Allfiles/')
        text = text.replace('../../../../Labfiles/', '../../Labfiles/')
        text = text.replace('(../index.md)', '(../../index.md)')
        text = re.sub(r'\]\(/(azure|fabric|microsoft-copilot-studio|microsoft-365)/',
                      r'](https://learn.microsoft.com/en-us/\1/', text)
        text = text.replace('`https://github.com/hopero929/caip.git`',
                            '`https://github.com/okalb/mslearn-ai-agent-impact-dev.git`')
        text = text.replace("the provider-approved `L400-unify-data` revision",
                            'the pinned `development` revision recorded in your BYOS setup')
        text = text.replace('the private provider handout',
                            'the [BYOS setup and local environment record](../Setup.md)')
        if marker not in text:
            text = re.sub(r'(^# .+\n)', r'\1\n> **BYOS development copy:** Start with '
                '[repository setup](../Setup.md). Shared files are now local to this repository. '
                'Live runtime, tenant integration and cloud recovery gates remain blocked until '
                'the setup contract is implemented and tested. Retained provider references '
                'do not imply an available hosted environment.\n', text, count=1, flags=re.M)
        file.write_text(text, encoding='utf-8', newline='\n')
    index = ROOT / 'index.md'
    text = index.read_text(encoding='utf-8')
    text = text.replace('../../../Labfiles/', 'Labfiles/')
    text = text.replace('A working copy of the `L400-unify-data` branch from your lab provider and the',
        'A working copy of this repository at the tested `development` revision, '
        '[BYOS setup](Instructions/Setup.md), and the')
    text = text.replace('(../04-caldova-governed-agents.md)',
        '(https://github.com/MicrosoftLearning/caip/blob/'
        'ad7f3e8361df2f7b44977221461f6c90718b7209/Instructions/Exercises/04-caldova-governed-agents.md)')
    if marker not in text:
        text = re.sub(r'(^# .+\n)', r'\1\n> **BYOS development copy:** Shared source assets '
            'and offline core validation are included. This is not yet a cloud-delivery-ready '
            'lab. Read [setup](Instructions/Setup.md) and the '
            '[implementation status](docs/IMPLEMENTATION-STATUS.md) before starting.\n',
            text, count=1, flags=re.M)
    index.write_text(text, encoding='utf-8', newline='\n')
    (ROOT / 'Allfiles/read-me.md').write_text(
        '# Shared assets\n\nThe pinned Caldova data, notebook, event simulator and policies '
        'are in `L300-TW-Data`. The legacy directory name is retained to preserve source '
        'paths; these assets support the L400 core profile. The isolated repair fixture is '
        'under `../Labfiles/04-caldova-agents`. See `../tools/shared-assets.lock.json` for '
        'provenance. No deployment credentials or instance state belong here.\n', encoding='utf-8')


def main() -> None:
    branch = git('branch', '--show-current').decode().strip()
    if branch != 'development':
        raise RuntimeError('This importer is restricted to the development branch')
    if LOCK.exists():
        print('Pinned shared assets already imported; no files overwritten.')
        return
    pending: list[tuple[str, bytes, dict]] = []
    for repo, commit, paths in SOURCES:
        with tempfile.TemporaryDirectory(prefix='caldova-source-') as folder:
            bare = Path(folder)
            git('init', '--bare', cwd=bare)
            git('fetch', '--depth=1', f'https://github.com/{repo}.git', commit, cwd=bare)
            actual = git('rev-parse', 'FETCH_HEAD', cwd=bare).decode().strip()
            if actual != commit:
                raise RuntimeError('Upstream commit mismatch')
            entries = git('ls-tree', '-rz', commit, '--', *paths, cwd=bare).split(b'\0')
            for entry in entries:
                if not entry:
                    continue
                metadata, raw_path = entry.split(b'\t', 1)
                mode, kind, blob = metadata.decode().split()
                path = raw_path.decode('utf-8')
                if kind != 'blob' or mode != '100644':
                    raise RuntimeError(f'Unexpected source object: {path}')
                target_path = f'licenses/{repo.replace("/", "-")}-LICENSE' if path == 'LICENSE' else path
                safe_path(target_path)
                raw = git('show', f'{commit}:{path}', cwd=bare)
                original_blob = hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()
                if original_blob != blob:
                    raise RuntimeError(f'Blob verification failed: {path}')
                result = raw
                if path.endswith('.md'):
                    result = normalize_markdown(raw.decode('utf-8'), path, repo, commit).encode('utf-8')
                pending.append((target_path, result, {
                    'path': target_path, 'source_repository': repo, 'source_commit': commit,
                    'source_path': path, 'upstream_git_blob': blob,
                    'upstream_sha256': digest(raw), 'imported_sha256': digest(result),
                    'modified_on_import': result != raw,
                }))
    if len({path for path, _, _ in pending}) != len(pending):
        raise RuntimeError('Duplicate import destinations')
    for path, raw, _ in pending:
        target = safe_path(path)
        if target.exists() and target.read_bytes() != raw:
            raise RuntimeError(f'Refusing to overwrite existing file: {path}')
    for path, raw, _ in pending:
        target = safe_path(path)
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(raw)
    patch_l400_instructions()
    LOCK.write_text(json.dumps({'schema_version': 1, 'project': '41-620-21',
        'scope': 'Shared assets only; not a cloud-readiness certificate',
        'files': [metadata for _, _, metadata in sorted(pending)]}, indent=2) + '\n', encoding='utf-8')
    print(f'Imported and verified {len(pending)} pinned files; learner defects preserved.')

if __name__ == '__main__':
    main()
