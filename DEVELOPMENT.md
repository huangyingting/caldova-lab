# Development workspace for 41-620-21

Private development copy: `okalb/mslearn-ai-agent-impact-dev`.
Authoritative lab: `MicrosoftLearning/mslearn-ai-agent-impact`.

## Baselines and provenance

- Microsoft lab baseline: `87ebaeb03cdd4727cff74c68208644e8ad74487e`.
- Initial development branch: `94bcbd861e9ccb25c406b7fd584c0ca5ec8cc074`.
- Shared CAIP assets: `ad7f3e8361df2f7b44977221461f6c90718b7209`.
- Historical L400 specification supplements: `8114fb65756ed442c0f470434e2b7ec2ad686cad`
  from `hopero929/caip`; these do not replace the authoritative Microsoft lab.
- Original copyright/license notices are preserved in `LICENSE` and `licenses/`.
- `tools/shared-assets.lock.json` records every imported asset and any import-time change.

This repository contains a **snapshot import**, not upstream commit ancestry. Keep
`main` as the clean imported baseline. Do not use an unconditional `git merge upstream/main`
against unrelated histories. Compare pinned revisions and apply reviewed changes.

## Working rules

- Work on `development` or a feature branch; do not modify main or the Microsoft source.
- Never commit credentials, instance configuration, raw tenant evidence or local state.
- Keep core and qualification-fixture separate. Never repair the intentional starter bug
  as part of environment setup.
- Original imported source hashes are preserved; reviewed development changes are pinned
  separately in `tools/development-assets.lock.json` and checked. The one-time importer refuses preexisting conflicting
  files; after the lock exists it does not overwrite local edits.
- Offline tests do not establish live integration, authorization or learner readiness.
- Preserve the L400 implementation, diagnosis, repair, optimization and readiness outcomes.

## Runtime engineering

Use [runtime instructions](Instructions/Runtime.md) for the supplied cloud adapters,
separate core/fixture images, service settings and authenticated deployment commands.
Pin SDK versions in `requirements.lock.txt`; update the lock and contract checks together.
Never put actual tenant configuration or raw live evidence in a commit.

## Automated initialization and validation

The development workflow imports pinned public source assets, fixes relocation links,
runs offline checks, and commits only those source changes to development. It has no
Microsoft cloud credentials and performs no Azure, Fabric or tenant deployment.
Its GitHub write token is available only to the final commit step; checkout does not
persist credentials. It never force-pushes and refuses a changed branch head.

See [implementation status](docs/IMPLEMENTATION-STATUS.md) for completed and remaining work.
