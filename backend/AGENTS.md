# Working rules

## Development location

All development and image builds use VM-laptop. Follow the canonical VM/build,
checkout and deployment procedure in `/home/dev/projects/AGENTS.md`; older VPS
build commands and former laptop/VPS workspace paths in this repository are
superseded. The VPS only receives prepared artifacts for requested deployments.
Apple builds retain the existing macOS runner exception under that procedure.

## Keep it simple

This is a small personal project. Use the simplest maintainable implementation.
A couple of minutes of deployment downtime is acceptable. Prefer copying files
and restarting one process. Keep setup separate from routine deployment. Do not
add release frameworks, zero-downtime machinery, compatibility layers, feature
flags or abstractions for hypothetical scale. Preserve authentication, credential
privacy and protection against real data loss. Explain a concrete need before
adding complexity. Stay within the requested behavior; no unsolicited features.

## Repository workflow

Canonical repository: `agawlbb/coffey-table-recipes`; default branch: `main`.
Follow the VM-wide working procedure in `/home/dev/projects/AGENTS.md`.
Use the existing checkout on `main`, one task at a time; no routine task
branches, extra worktrees or ownership claims. Commit and push completed source changes to `main`.
Use only relevant checks; do not repeat passing checks without a concrete reason.
Questions and status checks are read-only. Preserve unrelated work and credentials.
Deploy only when the user explicitly requests deployment. In every answer state
whether deployment and an app build are needed; do not automatically do either.

This directory contains the VPS backend in the combined repository. InMotion is retired.
Do not create repositories, rewrite published history or change protections
unless explicitly requested.

## Development, data and deployment

- Use VM-laptop development through `dev COMMAND...`. Respect workspace instructions.
- Keep credentials, private config, dependencies, logs and generated files out
  of Git. Dependencies are project-local and locked. Never print secrets.
- The persistent MariaDB database runs on the VPS private database network. Never use production data
  or production containers for development tests. Use disposable SQLite fixtures.
- The owner's requirements define correctness; existing tests are evidence, not
  additional requirements. Test failures never authorize adding unrequested
  restrictions, version comparisons, conflict handling or other behavior.
- Before editing, state the observable behavior and smallest relevant checks.
  Use affected PHP fixtures or wire checks for the behavior changed, deployment
  tooling tests only when that tooling changes, and diff review for documentation.
  A full suite requires an explicit request for that suite; a deployment, release,
  shared-code change, merge or push does not authorize it. Explain a concrete
  reason before broadening focused checks. Do not repeat passing checks without
  a relevant new change, failure or unresolved concern.
- Classify a failing test before changing code: fix requested behavior; remove or
  correct tests imposing unwanted behavior; ask about unclear product decisions.
  Test observable outcomes rather than internal counters, queue layouts or retry
  counts. Preserve useful authentication, account isolation and actual user-data
  protection coverage. Do not retain obsolete tests as a competing specification.
- Separate test execution from build/deployment/delivery. Keep live health,
  deployed-source and package verification, but no automatic test-suite hooks.
  Report exactly what was checked and its limits; passing tests do not establish
  untested requirements. A test cleanup does not authorize production changes.
- Keep private/state directories outside replaced code. Routine deployment copies
  source and restarts the existing process. No cPanel credential belongs here.
- Schema changes and credential imports are explicit setup/maintenance actions,
  never recurring deployment steps. Preserve SQL transactions and replay receipts.
- This repository does not build or publish the app or install the HA integration.

- Child mode for shopping is enforced by hiding app editing controls. Do not add
  server-side child-mode restrictions or an inMotion HTTP policy dependency.

## VPS CPU policy

Production uses `cpu_shares: 1024`; shared development uses `cpu_shares: 128`.
Do not set `cpus`, `cpu_quota` or `deploy.resources.limits.cpus` hard caps.
Preserve existing memory, swap, process, security and restart settings. Deployment
must retain the policy in its installed Compose configuration and verify
`CpuShares=1024` and effective `/sys/fs/cgroup/cpu.max` beginning with `max`.
The VPS reference is `agawlbb/vps_admin`, branch `work`, commit `9463376`.

## Current VPS deployment

Use [DEPLOYMENT.md](DEPLOYMENT.md) for standard container preparation, rsync and restricted
SSH deployment. Older host-administrator deployment scripts are not the routine
path. Infrastructure and migration changes require separate authorization.

## GitHub Actions runners

Use only standard GitHub-hosted runners. Never select larger or paid runners,
including `-large`, `-xlarge`, GPU runners, or custom paid runner pools, even
for public repositories. Public repository status does not make larger runners
free. Apply this rule to `runs-on`, matrices, reusable workflows, workflow inputs,
and manual dispatches; do not provide a paid-runner option or fallback. Current
standard examples include `ubuntu-latest`, `windows-latest`, `macos-15`, and
`xcode-27` (without `-xlarge`). Verify unfamiliar labels against GitHub's official
runner and billing documentation before use. If a job cannot complete on a
standard runner, report the limitation instead of switching to a paid runner.
Build and release authorization requirements still apply.
