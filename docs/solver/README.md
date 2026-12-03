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

An issue participates only if it has a **live** acceptance manifest:

1. A fenced `ac` block in the issue body **preceded by the invisible marker
   `<!-- ac-manifest -->`**. The marker is what makes the block live; an
   ```ac block without it is inert documentation. (This rule exists because
   the first live run parsed a documentation example in a proposal issue as
   a real manifest, failed it, and reopened the issue.)

````markdown
<!-- ac-manifest -->
```ac
- id: drift-clean
  check: scripts/check-drift.sh
  expect: exit 0
- id: ci-green
  check: gh run list --branch main --limit 1 --json conclusion --jq '.[0].conclusion'
  expect: equals success
```
````

2. A repo file `.github/issue-manifests/issue-<n>.yml` (repo-managed
   manifests are live by definition):

```yaml
prereq: test -f bench/run.sh
criteria:
  - id: harness-green
    check: make bench
    expect: exit 0
```

Fields:

- `prereq` (optional, repo files and marked body blocks) — a command that
  must succeed for the manifest to be active.
- `id` — short name used in the evidence table.
- `check` — a shell command run on the merge commit (PR mode) or on current
  `main` (guard mode), with a 300s timeout. Keep checks deterministic and
  read-only.
- `expect` — one of `exit 0` (default), `equals <value>` (compares the last
  output line, whitespace-stripped), `contains <substring>`.

Issues without a live manifest are left to manual closure — the mechanism is
opt-in per issue.

## Dormant ≠ failing

If `prereq` fails, the manifest is **dormant**: the issue is neither closed
nor labeled `closure-blocked`, a stale `closure-blocked` label is removed,
and an issue auto-closed by the referencing PR is reopened silently. Use
`prereq` whenever a manifest's checks depend on tooling that another PR will
introduce — it distinguishes "the fix failed" from "the fix is not built
yet".

## Waivers (escape hatch)

An operator can waive one criterion so a manifest cannot deadlock an issue:

```bash
gh workflow run issue-solver -f pr_number=<n> \
  -f waive_criterion=<id> -f waive_reason="criterion obsolete; superseded by #X"
```

The waiver is recorded in the evidence table and the Solution comment. A
waiver without a reason is ignored.

## What the solver does

Triggered by `.github/workflows/issue-solver.yml`:

1. **On PR merge** (`pull_request.closed` with `merged == true`): for every
   issue the PR body references (`#N` in any form), evaluate its manifest on
   the merge commit.
2. **Solution comment**: posts a comment with the resolving PR, the merge
   commit, and an evidence table (criterion → command → result → output
   tail). Repeated runs **update the same comment in place** (hidden
   marker) instead of posting duplicates. Evidence is saved to
   `docs/solver/evidence-<issue>-<sha>.md` and uploaded as the
   `solver-evidence` workflow artifact.
3. **Closure policy**:
   - All criteria pass → label `solved-verified`, close as **Done**
     (a stale `closure-blocked` label is removed).
   - Any criterion fails → label `closure-blocked`, issue stays open (or is
     **reopened** if a closing keyword already auto-closed it), with the
     failing rows in the comment.
   - Manifest dormant (`prereq` unmet) → no label, no closure; see above.
4. **Daily guard** (scheduled): re-verifies issues closed within the last
   7 days (label `solved-verified`) against current `main`. A criterion that
   regresses reopens the issue with fresh evidence. **A closed issue never
   outruns a red `main`.** The guard also runs **label hygiene**: issues
   carrying `solved-verified` / `closure-blocked` without a live manifest
   get the label stripped and a one-time note — solver-managed labels are
   solver output, not free decoration.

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
