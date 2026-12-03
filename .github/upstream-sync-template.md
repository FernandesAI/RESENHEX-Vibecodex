# Sync: absorb upstream <short-sha>

## Absorbed upstream range

`<old-base>..<new-upstream-sha>`

## Checklist

- [ ] Merge clean (`make sync-upstream` exited 0)
- [ ] `make ci` green
- [ ] `make sync-upstream` idempotent (re-run reports "already absorbed")
- [ ] `scripts/check-drift.sh` clean outside the allowlist

## Merge policy

Sync PRs merge autonomously under the automerge bot's full guard set (CI
green on the exact head sha, drift clean, no `hold` label) — the operator
promoted them to the S4-equivalent tier (issue #21,
docs/automerge.md). Add the `hold` label to pause a sync PR; deleting the
automerge workflow restores the human gate.

Merge with a merge commit (do not squash) so `main` keeps upstream
ancestry and the next sync stays a true no-op check.
