# Verified Closure (VC) — issue-solver

Evidence-gated auto-solve and close for issues. A PR that fixes an issue
should also *prove* the fix; this pipeline makes that proof the closure
condition. Design proposal: [#7](https://github.com/FernandesAI/RESENHEX-Vibecodex/issues/7).

## The problem it solves

- GitHub's closing keywords (`Closes #N`) close an issue **instantly on
  merge, before CI on `main` runs**.
- Closed issues carry no record of what the solution was or how it was
  verified.
- "Done" is unverifiable — nothing ties the issue's acceptance criteria to a
  check that actually ran.

The same ROADMAP non-goal applies here as everywhere else: **no unverifiable
done**. The solver closes an issue only against evidence.

## Acceptance manifests

An issue participates only if it has a machine-readable acceptance manifest,
in either (both checked, body wins):

1. A fenced `ac` block in the issue body:

````markdown
```ac
- id: drift-clean
  check: scripts/check-drift.sh
  expect: exit 0
- id: ci-green
  check: gh run list --branch main --limit 1 --json conclusion --jq '.[0].conclusion'
  expect: equals success
```
````

2. A repo file `.github/issue-manifests/issue-<n>.yml`:

```yaml
criteria:
  - id: harness-green
    check: make bench
    expect: exit 0
```

Fields:

- `id` — short name used in the evidence table.
- `check` — a shell command run on the merge commit (PR mode) or on current
  `main` (guard mode), with a 300s timeout. Keep checks deterministic and
  read-only.
- `expect` — one of `exit 0` (default), `equals <value>` (compares the last
  output line, whitespace-stripped), `contains <substring>`.

Issues without a manifest are left to manual closure — the mechanism is
opt-in per issue.

## What the solver does

Triggered by `.github/workflows/issue-solver.yml`:

1. **On PR merge** (`pull_request.closed` with `merged == true`): for every
   issue the PR body references (`#N` in any form), evaluate its manifest on
   the merge commit.
2. **Solution comment**: posts a comment with the resolving PR, the merge
   commit, and an evidence table (criterion → command → result → output
   tail). Evidence is saved to `docs/solver/evidence-<issue>-<sha>.md` and
   uploaded as the `solver-evidence` workflow artifact.
3. **Closure policy**:
   - All criteria pass → label `solved-verified`, close as **Done**.
   - Any criterion fails → label `closure-blocked`, issue stays open (or is
     **reopened** if a closing keyword already auto-closed it), with the
     failing rows in the comment.
4. **Daily guard** (scheduled): re-verifies issues closed within the last
   7 days (label `solved-verified`) against current `main`. A criterion that
   regresses reopens the issue with fresh evidence. **A closed issue never
   outruns a red `main`.**

Manual run: `gh workflow run issue-solver -f pr_number=<n>` (solve) or
`gh workflow run issue-solver` (guard). Local dry run:
`GITHUB_REPOSITORY=<owner/repo> bash scripts/issue-solver.sh --dry-run <pr-number>`.

## Anti-gaming rules

- Only issues closed **by the solver** get `solved-verified`. The daily guard
  audits closures made by hand on issues that carry a manifest.
- The workflow never edits an issue body, deletes comments, or dismisses
  reviews. Token permissions: `issues: write`, `pull-requests: read`,
  `contents: read`, `actions: read`.
- PRs should prefer **`Refs #N`** over `Closes #N` when the issue has a
  manifest, so the solver gates the closure. A plain `Closes #N` still works:
  the solver verifies after the fact and reopens on failure.
- Checks are commands from the repo, run in CI — they cannot be claimed, only
  executed.

## Project board status

The workflow does not touch GitHub Projects directly (Projects v2 mutations
need a scoped token the default `GITHUB_TOKEN` lacks). Board status follows
from labels instead; if desired, a project workflow rule can map
`solved-verified` → Done and `closure-blocked` → In progress.

## Roadmap fit

The evidence bundle is the artifact the future Proof-of-Review pipeline
(ROADMAP PR-046) consumes; the reopen guard is a miniature of the canary +
auto-revert loop (PR-043 / PR-051). VC is the issue-tracker slice of M7/M8,
arriving early and independently.
