# Upstream sync

This fork is one-way downstream of [BaaRai/ARTEX](https://github.com/BaaRai/ARTEX).
Two tools keep the relationship healthy:

- `make sync-upstream` — merge upstream `main` into the fork.
- `scripts/check-drift.sh` — report and enforce how much the fork diverges.

## `make sync-upstream`

```bash
make sync-upstream              # merge locally
make sync-upstream-open-pr       # additionally push and open a sync PR
```

What it does:

1. Fetches upstream `main` (remote `upstream` if configured, otherwise by URL).
2. Creates the branch `sync/upstream-<short-sha>` for the target upstream SHA.
3. Three-way merges the new upstream tip into the sync branch.
4. On success: prints the absorbed upstream commit count and list, exits 0.
5. On conflict: writes `docs/sync/conflicts-<short-sha>.md` (per-file status
   and conflict hunks) and exits 1 **without aborting**, so you can inspect
   the merge-in-progress tree.

Why merge and not rebase: sync PRs are merged with merge commits (policy
below), so `main`'s history interleaves fork lines with upstream lines and
no single fork point exists. Replaying that history with `git rebase`
re-applies both fork lines and already-absorbed upstream commits — the
conflict set grows every sync. A three-way merge has bounded conflicts:
only hunks that genuinely overlap, resolved once.

Idempotency:

- Re-running on an already-synced tree is a no-op ("already absorbed").
- Re-running after a failed merge aborts the in-progress merge (or an older
  in-progress rebase) and re-attempts from the same base; the conflicts
  report for the same upstream SHA is overwritten, never duplicated.

### Recovering from a conflict

```bash
make sync-upstream                       # fails, leaves merge in progress
cat docs/sync/conflicts-<sha>.md         # what conflicts and why
# resolve the files (see below), then:
git add <resolved files>
git commit                               # completes the merge
```

Only two areas are expected to conflict: `internal/vibecodex/` and
`cmd/resenhex-vibecodex/` (renamed from `cmd/artex`, see
[docs/migration.md](../docs/migration.md)). **A conflict anywhere else means
the additive-only constraint was violated** — a fork change edited an
upstream file beyond the mechanical renames. Revert the offending fork
change; do not resolve the conflict in favor of the fork.

When you want the PR opened for you:

```bash
make sync-upstream-open-pr
```

This pushes `sync/upstream-<short-sha>` and opens a PR against `main` using
[.github/upstream-sync-template.md](../.github/upstream-sync-template.md).
It never pushes or opens a PR when the merge conflicts.

## `scripts/check-drift.sh`

```bash
scripts/check-drift.sh           # table on stdout, exit 0/1
scripts/check-drift.sh --report  # also writes docs/sync/drift-<sha>.md
```

It compares the fork tree against upstream `main` and reports:

- **Changed in both** — files that exist on both sides with different
  content, with insertions/deletions. Allowlisted paths and files that are
  equal after normalizing FORK-001's mechanical renames (module path,
  `cmd/artex` → `cmd/resenhex-vibecodex`, `/out` + `/app` binary paths) are
  marked ✓. Anything else is **⚠ drift**.
- **Upstream new** — files that exist upstream but not in the fork yet;
  informational, absorbed by the next sync.
- **Fork new** — files only the fork has; expected for allowlisted
  fork-only paths, **⚠ drift** when not allowlisted.

Exit code: `0` when there is no ⚠ drift, `1` when any file outside
`scripts/drift-allowlist.txt` differs from upstream. CI runs this on every
push and PR (`sync-check` job); a drift failure blocks merge.

## The rule

**Any drift outside the allowlist is a bug in the fork, not in upstream.**
Fix the fork; do not relax the allowlist. The allowlist exists only because
the fork legitimately owns those paths (the capability layer, the renames,
fork automation). It is not a license to edit upstream files.

## Adding a new fork-only file

Add it to `scripts/drift-allowlist.txt` in the **same PR** that introduces
it, with a one-line justification in the PR body. CI will fail on any
fork-only path that is not registered, so the list stays an accurate map of
what the fork owns.

## Sync PRs are human-gated

Sync PRs are merged by the operator — or, after Phase 8, by the Self-Merge
Pipeline at S4. They are never merged by an autonomous producer: a sync PR
is exactly the kind of change that should pass through a human gate.
