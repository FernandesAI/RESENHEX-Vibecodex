#!/usr/bin/env bash
# Merge BaaRai/ARTEX:main into this fork's checkout.
#
# Usage:
#   scripts/sync-upstream.sh            merge locally, print absorbed commits
#   scripts/sync-upstream.sh --open-pr  additionally push and open a sync PR
#
# Strategy: merge, not rebase. The fork merges its sync PRs with merge
# commits (docs/sync/README.md), so main's history interleaves fork lines
# with upstream lines and no single fork point exists; replaying that
# history with `git rebase` is unsound (it replays both fork lines and
# upstream commits that are already absorbed). A three-way merge has
# bounded conflicts: only hunks that genuinely overlap, resolved once.
#
# Behavior:
#   - No-op when upstream is already fully absorbed (idempotent).
#   - Re-attempts cleanly after a previously failed run (aborts any
#     in-progress merge/rebase first, never duplicates
#     docs/sync/conflicts-*.md for the same upstream SHA).
#   - On conflict: writes docs/sync/conflicts-<short-sha>.md and exits 1
#     WITHOUT aborting, so a human can inspect the merge-in-progress tree.
#   - --open-pr pushes and opens a PR only when the merge is clean.
set -euo pipefail

UPSTREAM_URL="${UPSTREAM_URL:-https://github.com/BaaRai/ARTEX.git}"
UPSTREAM_REF="${UPSTREAM_REF:-main}"
SYNC_BRANCH_PREFIX="sync/upstream-"
CONFLICT_DIR="docs/sync"
TEMPLATE=".github/upstream-sync-template.md"

OPEN_PR=0
for arg in "$@"; do
  case "$arg" in
    --open-pr) OPEN_PR=1 ;;
    *) echo "sync: unknown argument: $arg (usage: sync-upstream.sh [--open-pr])" >&2; exit 2 ;;
  esac
done

die() { echo "sync: $*" >&2; exit 1; }

in_progress_merge() {
  [ -d .git/MERGE_HEAD ] || git rev-parse -q --verify MERGE_HEAD >/dev/null 2>&1
}

in_progress_rebase() {
  [ -d .git/rebase-merge ] || [ -d .git/rebase-apply ]
}

# Idempotency: a previous failed run leaves the merge (or an older rebase)
# in progress; abort it so this run re-attempts from the same base.
if in_progress_rebase; then
  echo "sync: aborting in-progress rebase from a previous failed run"
  git rebase --abort
fi
if in_progress_merge; then
  echo "sync: aborting in-progress merge from a previous failed run"
  git merge --abort
fi

# Tracked-file changes block a merge; untracked generated reports under
# docs/sync/ do not.
[ -z "$(git status --porcelain -uno)" ] || die "working tree not clean; commit or stash first"

# Fetch upstream by remote name when present, otherwise by URL.
if git remote get-url upstream >/dev/null 2>&1; then
  git fetch upstream "$UPSTREAM_REF" >/dev/null
else
  git fetch "$UPSTREAM_URL" "$UPSTREAM_REF" >/dev/null
fi
UPSTREAM_SHA="$(git rev-parse FETCH_HEAD)"
SHORT="$(printf '%s' "$UPSTREAM_SHA" | cut -c1-8)"
BRANCH="${SYNC_BRANCH_PREFIX}${SHORT}"

# No-op when upstream is already an ancestor of the current tip.
if git merge-base --is-ancestor "$UPSTREAM_SHA" HEAD; then
  echo "sync: upstream ${SHORT} already absorbed; nothing to do"
  exit 0
fi

# Reuse the sync branch for this upstream SHA when it exists, so re-runs
# re-attempt from the same base.
if git show-ref --verify --quiet "refs/heads/${BRANCH}"; then
  git checkout -q "$BRANCH"
  echo "sync: re-attempting on existing branch ${BRANCH}"
else
  git checkout -q -b "$BRANCH"
  echo "sync: created branch ${BRANCH}"
fi

absorbed="$(git rev-list --count "HEAD..${UPSTREAM_SHA}")"
if [ "$absorbed" -eq 0 ]; then
  echo "sync: upstream ${SHORT} already absorbed; nothing to do"
  exit 0
fi
OLD_UPSTREAM_BASE="$(git merge-base HEAD "$UPSTREAM_SHA")"

if git merge --no-edit "$UPSTREAM_SHA" 2>/tmp/sync-merge.err; then
  echo "sync: absorbed ${absorbed} upstream commit(s) into ${BRANCH}"
  echo "sync: absorbed upstream commits:"
  git log --oneline --reverse "${OLD_UPSTREAM_BASE}..${UPSTREAM_SHA}" | sed 's/^/  /'
  if [ "$OPEN_PR" -eq 1 ]; then
    body="$(sed -e "s|<old-base>|${OLD_UPSTREAM_BASE}|g" \
                 -e "s|<new-upstream-sha>|${UPSTREAM_SHA}|g" \
                 -e "s|<short-sha>|${SHORT}|g" "$TEMPLATE")"
    title="sync: absorb upstream ${SHORT}"
    git push -u origin "$BRANCH"
    gh pr create --base main --head "$BRANCH" --title "$title" --body "$body"
    echo "sync: opened PR for ${BRANCH}"
  fi
  exit 0
fi

# Merge conflicted: report and exit 1 without aborting.
mkdir -p "$CONFLICT_DIR"
CONFLICTS="$(git diff --name-only --diff-filter=U)"
REPORT="${CONFLICT_DIR}/conflicts-${SHORT}.md"
{
  echo "# Sync conflict report — upstream ${SHORT}"
  echo
  echo "- Merge base: \`$(git rev-parse --short "$OLD_UPSTREAM_BASE")\`"
  echo "- Upstream: \`${UPSTREAM_SHA}\`"
  echo "- Merge is left in progress; resolve, then \`git commit\` to complete it."
  echo
  for f in $CONFLICTS; do
    echo "## $f"
    echo
    echo '```'
    git status --porcelain -- "$f"
    echo '```'
    echo
    echo '```diff'
    git diff -- "$f" || true
    echo '```'
    echo
  done
} > "$REPORT"

conflict_count="$(printf '%s\n' "$CONFLICTS" | wc -l)"
echo "sync: merge conflicted in ${conflict_count} file(s):" >&2
echo "$CONFLICTS" | sed 's/^/  ⚠ /' >&2
echo "sync: conflict report written to ${REPORT}; merge left in progress" >&2
exit 1
