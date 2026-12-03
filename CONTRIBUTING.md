# Contributing

## First contribution

- **Share feedback.** Check [open issues](https://github.com/BaaRai/ARTEX/issues) for the same problem or proposal and add any new details there. For a new idea, explain what you were trying to do and what would make it easier.
- **Report a problem.** Include a short reproduction and the relevant environment. For a UI issue, a sanitized screenshot and the browser version can help. Remove credentials, private URLs, and sensitive task data before posting.
- **Report a security issue.** Do not open a public issue for a vulnerability; follow [SECURITY.md](SECURITY.md) to report it privately.
- **Send a small change.** A documentation correction or a focused UI improvement is a good place to start. Check [open pull requests](https://github.com/BaaRai/ARTEX/pulls) for overlapping work and refer to the relevant issue in your PR so readers can find the discussion.

## Pull requests

- **At most 7 open pull requests per contributor.** The repository enforces this with GitHub's pull request creation limit, drafts included: when you reach it, close or merge one before opening another. Review is manual, one change at a time, so a larger batch makes the queue unmanageable and slows everyone down, including you. If you have more changes queued, open one issue that lists them and wait for the current ones to be reviewed.
- **One focused change per PR.** If a change has independent parts, split it into a small number of PRs and say in each description what the other parts depend on.
- **Keep the review size bounded.** Aim for at most 2,500 changed lines and 15 files. A larger change is not rejected for its size: it is parked with the `feature` label and stays open, and we ask you to split it by subsystem, for example storage, API, UI and tests, into PRs under that size. The PR is the unit of review, not the unit of the feature.
- **Low-risk changes have a larger allowance.** Localization files, documentation, generated code and test fixtures can go up to 5,000 lines or 30 files when the change is mechanical and a key-parity check, a schema check or a test verifies it. Say in the description how you verified it.
- **Security, concurrency and database changes stay small.** They are reviewed line by line, with an automated audit pass before merge; split early and keep the risky part isolated.
- **Every PR gets a first answer.** A parked PR stays open; address the split request and ask for review again. Duplicate or superseded PRs are closed with the reason and the number of the PR that replaces them.
- **Describe the change.** State the problem, the behavior change and what you tested. A pull request with no description is a request for changes.
- **Provider support stays generic.** Any OpenAI- or Anthropic-compatible endpoint works through a model profile; provider convenience goes in as a neutral preset (name and base URL) or a docs recipe, with no vendor logos, promotional codes, baked vendor endpoints, or vendor-specific environment variables. A new wire format needs a schema migration, a profile save/load test, and a live connection test.

## Staying in sync with upstream

This fork is one-way downstream of [BaaRai/ARTEX](https://github.com/BaaRai/ARTEX):
we absorb upstream changes; we never push to upstream or open PRs against it.

One-time setup — add the upstream remote:

```bash
git remote add upstream https://github.com/BaaRai/ARTEX.git
git fetch upstream
```

Merge fresh upstream into your work:

```bash
git fetch upstream
git merge upstream/main
```

Or use the automation (see [docs/sync/README.md](docs/sync/README.md)):

```bash
make sync-upstream              # merge upstream/main locally
make sync-upstream-open-pr       # additionally push and open a sync PR
scripts/check-drift.sh          # report divergence from upstream
```

**Expected conflict areas.** Conflicts during a sync are bounded to hunks
where a fork change genuinely overlaps an upstream change: the mechanical
import-path renames in upstream `.go` files, `internal/vibecodex/`, and
`cmd/resenhex-vibecodex/` (renamed from
`cmd/artex`; see [docs/migration.md](docs/migration.md)). A conflict anywhere
else is a signal that the additive-only constraint was violated somewhere —
the fork edited an upstream file beyond a mechanical import-path rename.
Fix it by reverting the offending fork change, not by resolving the conflict
in favor of the fork.

**Drift enforcement.** `scripts/check-drift.sh` fails on any difference from
upstream outside the allowlist in `scripts/drift-allowlist.txt`, and CI runs
it on every push and PR. If you introduce a new fork-only file, add it to
`scripts/drift-allowlist.txt` in the same PR, with a one-line justification
in the PR body.

## Auto-merge

A PR can merge itself once every required check is green: a human adds the
`automerge` label, the `automerge` workflow runs the guards in
`scripts/automerge-guard.sh`, and on success arms GitHub native auto-merge
(merge commit). Docs/scripts/skills changes self-merge by default;
anything else also needs the `operator-approved` label. Sync PRs
(`sync/*`) are never auto-merged. Details: [docs/automerge.md](docs/automerge.md).

## Closing issues

A PR that fixes an issue should reference it in the body. If the issue
carries an acceptance manifest (` ```ac ` block or
`.github/issue-manifests/issue-<n>.yml`), prefer **`Refs #N`**: the
`issue-solver` workflow verifies every criterion on the merge commit, posts
an evidence table, and closes the issue as Done — or keeps it open with the
failing rows. Prefer `Closes #N` only for issues without a manifest.
Details: [docs/solver/README.md](docs/solver/README.md).

## Updating Docker image pins

The Dockerfile and the PostgreSQL service in `docker-compose.yml` use a readable tag followed
by a digest. Review these pins regularly for upstream security updates. When refreshing a pin,
run `docker buildx imagetools inspect <image>:<tag>` and use the top-level index digest. Check
that the index includes `linux/amd64` and `linux/arm64` before proposing the update. Record the
old and new digests in the PR so reviewers can verify the change.

## Issues

- One problem per issue. Include the version or commit, what you ran and what you expected.

## Security

- Do not open a public issue for a vulnerability in ARTEX itself. Follow the [private reporting instructions](SECURITY.md#reporting-a-vulnerability).
