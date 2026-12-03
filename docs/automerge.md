# Auto-merge automation

Label-gated, CI-gated auto-merge for fork-owned PRs. This is the fork's
practical stand-in for the roadmap's S4 merge protocol (PR-049): a narrow,
brake-first mechanism that removes a human click without removing human
judgment.

## How it works

Two steps, deliberately separated:

1. **A person adds the `automerge` label** to a PR. This triggers
   `.github/workflows/automerge.yml`.
2. **The workflow runs the guards** in `scripts/automerge-guard.sh`. If every
   guard passes, it arms [GitHub native auto-merge](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-auto-merge-for-pull-requests-in-your-repository)
   with a **merge commit**. GitHub then merges the PR itself once every
   required check is green.

If any guard fails, the workflow fails and nothing is armed. The PR merges
only when a human re-triggers (fix + re-label) or merges manually.

## The guards

`scripts/automerge-guard.sh <pr-number>` refuses unless **all** of these hold:

| # | Guard | Rationale |
|---|-------|-----------|
| 1 | `automerge` label present | Auto-merge is opt-in per PR, never a default. |
| 2 | Base branch is `main`; author is OWNER / MEMBER / COLLABORATOR | No first-time or outside contributions self-merge. |
| 3 | Head branch is not `sync/*` | Sync PRs are always human-gated (see [docs/sync/README.md](sync/README.md)) — a sync PR is exactly the kind of change that must pass a human gate. |
| 4 | Path gate (below) | Limits what can self-merge to fork-owned, low-risk surfaces. |
| 5 | `scripts/check-drift.sh` passes | The additive-only contract from FORK-001 is enforced at merge time, not just in CI on the branch. |
| 6 | PR is `MERGEABLE` | No conflicted state is ever armed. |

## Path gate: Tier-A vs Tier-B

Guard 4 classifies every changed file:

**Tier-A** — fork-owned docs/scripts/infrastructure, auto-mergeable:

- `README.md`, `ROADMAP.md`, `CONTRIBUTING.md`, `Makefile`, `.env.example`
- `docs/**`, `scripts/**`, `skills/**`
- `.github/upstream-sync-template.md`

**Tier-B** — everything else (engine code, `internal/`, `server/`, database
schema, CI workflow files, `go.mod`, Docker files, `internal/vibecodex/**`).
A Tier-B file is auto-mergeable **only** if the PR also carries the
**`operator-approved`** label, added by a human after reviewing it.

The design intent: the default self-merge surface is documentation,
scripts, and skills — where review is cheap and regressions are shallow.
Anything that can change engine behavior requires an explicit, per-PR human
blessing.

## Repo prerequisites

The workflow needs these one-time repo settings (owner, via API or UI):

- **Settings → General → Pull Requests → Allow auto-merge** must be enabled
  (`allow_auto_merge=true`). Without it, `gh pr merge --auto` fails.
- Labels: `automerge` (this triggers the workflow) and `operator-approved`
  (Tier-B escape hatch).
- Recommended: **Settings → General → Pull Requests → Automatically delete
  head branches** (`delete_branch_on_merge=true`).

## Required checks

Auto-merge fires only after **all required checks** on the PR are green.
The CI workflow (`sync-check`, build, tests, tagged build) should be marked
required on `main` in *Settings → Branches → Branch protection rules* for
this to be meaningful. If no checks are required, arming auto-merge is
equivalent to arming an immediate merge once the guard passes — keep that
in mind when trusting Tier-B approvals.

## What this automation cannot do

- It cannot label anything. Labels are added by people; the workflow only
  reacts to a `labeled` event. **The system cannot arm auto-merge on its own.**
- It cannot merge sync PRs. Guard 3 refuses them unconditionally, including
  when opened by the automation from `make sync-upstream --open-pr`.
- It cannot bypass branch protection. If required checks fail, GitHub holds
  the merge; the workflow has no mechanism to override that.
- It cannot force-push, delete branches, or alter repo settings. Its token
  permissions are `contents: read` and `pull-requests: write`.

This maps to the trust-ladder posture in
[docs/vibecodex.md](vibecodex.md): every self-merge mechanism is a brake,
promotion between tiers is measured and human-controlled, and the operator
remains the governance layer.
