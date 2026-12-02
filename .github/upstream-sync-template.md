# Sync: absorb upstream <short-sha>

## Absorbed upstream range

`<old-base>..<new-upstream-sha>`

## Checklist

- [ ] Rebase clean (`make sync-upstream` exited 0)
- [ ] `make ci` green
- [ ] `make sync-upstream` idempotent (re-run reports "already absorbed")
- [ ] `scripts/check-drift.sh` clean outside the allowlist

## Merge policy

Sync PRs are merged by the operator — or, after Phase 8, by the Self-Merge
Pipeline at S4. They are **never** merged by an autonomous producer: a sync
PR is exactly the kind of change that should pass through a human gate.

Merge with a merge commit (do not squash) so `main` keeps upstream
ancestry and the next sync stays a true no-op check.
