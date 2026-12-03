# Autonomous merge

This fork merges its own pull requests. The bot is
`.github/workflows/automerge.yml` + `scripts/automerge-guard.sh`
(+ `.github/scripts/automerge-sweep.sh`); its guards and brakes are below.
The operator delegated this tier deliberately (issue #21): the previous
label-gated design never fired, and manual merges were the bottleneck.

## How it works

1. **Trigger.** When the repo's `ci.yml` completes for a `pull_request`
   run — success only — the bot evaluates that PR **and then sweeps every
   open non-draft PR** (trigger PR first). The full sweep is deliberate:
   the scheduled 20-minute sweep does not fire in public forks (GitHub runs
   no cron there), and a trigger-branch-only evaluation would strand
   already-green PRs whenever the guard or sweep script changes on main
   (issue #25). Any green CI completion therefore re-evaluates everyone —
   the bot is self-healing without cron. `workflow_dispatch` evaluates one
   PR on demand; keep the cron for forks where scheduled workflows are
   enabled.
2. **Guards.** `scripts/automerge-guard.sh <pr> <head-sha>` must pass ALL of:
   - PR is open, not a draft, and targets `main`;
   - author is the repo owner, a member, or a collaborator — or the head
     branch is a **dependabot branch** (`dependabot/*`, the trusted
     dependency-bot tier, issue #23; all other guards still apply, and
     dependabot rebases are re-evaluated against their fresh green run
     rather than merged stale);
   - the head sha equals the sha the CI run validated — code pushed after
     the run started waits for its own green run;
   - the latest `ci.yml` run on that exact sha concluded `success`;
   - the `hold` label is absent (operator kill switch, below);
   - `scripts/check-drift.sh` passes — the ABD fidelity gate from the sync
     stack applies to merges too;
   - the PR is mergeable (no conflicts).
3. **Merge.** Merge commit, branch deleted. Sync PRs (`sync/upstream-*`)
   merge under the same guards — see the promotion note below.
4. **Receipt.** Every autonomous merge leaves a comment on the PR: the
   merged sha, the guard verdict, and a link to the bot run — a lightweight
   proof-of-merge consistent with the roadmap's PoR direction. A PR whose
   CI failed gets a one-time refusal notice; quiet refusals (draft, hold,
   conflicts, drift) are normal states and do not comment.

## Brakes

| Brake | Effect |
|---|---|
| `hold` label | Per-PR kill switch; the bot skips the PR immediately (self-bootstrapped). |
| Head-sha pinning | Nothing merges without a green `ci.yml` run on the exact sha. |
| Drift gate | A PR that breaks the additive-only contract cannot merge. |
| Concurrency | Single-flight (`automerge` group); merges never race each other. |
| Delete the workflow | Restores the human gate everywhere, instantly. |

## Sync PRs: promoted to the autonomous tier (S4-equivalent)

The original policy human-gated `sync/upstream-*` PRs ("a sync PR is exactly
the kind of change that should pass a human gate"). The operator promoted
them (issue #21, 2026-12-03) because the human gate was the operational
bottleneck and every sync PR had already been reviewed by construction
(merge of upstream content, drift-gated). A sync PR now merges autonomously
under the full guard set above. To reinstate the gate for a given PR, add
`hold`; to reinstate it globally, delete this workflow.

## What was wrong before (kept for the record)

The label-gated workflow (infra/automerge) triggered only on the
`automerge` label, which was never created; `gh pr merge --auto` with no
branch protection would have merged instantly on arming, before CI; and
`sync/*` was refused outright. Net effect: zero autonomous merges, manual
clicks on every PR.
