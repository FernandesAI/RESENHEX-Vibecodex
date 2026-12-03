#!/usr/bin/env bash
# Rebase this fork's checkout onto BaaRai/ARTEX:main.
#
# Usage:
#   scripts/sync-upstream.sh            rebase locally, print absorbed commits
#   scripts/sync-upstream.sh --open-pr  additionally push and open a sync PR
#
# Behavior:
#   - No-op when upstream is already fully absorbed (idempotent).
#   - Re-attempts cleanly after a previously failed rebase (aborts any
#     in-progress rebase first, never duplicates docs/sync/conflicts-*.md).
#   - On conflict: writes docs/sync/conflicts-<short-sha>.md and exits 1
#     WITHOUT aborting, so a human can inspect the rebase-in-progress tree.
#   - --open-pr pushes and opens a PR only when the rebase is clean.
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

in_progress_rebase() {
  [ -d .git/rebase-merge ] || [ -d .git/rebase-apply ]
}

# Idempotency: a previous failed run leaves the rebase in progress; abort it
# so this run re-attempts from the same base.
if in_progress_rebase; then
  echo "sync: aborting in-progress rebase from a previous failed run"
  git rebase --abort
fi

# Tracked-file changes block a rebase; untracked generated reports under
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
START_SHA="$(git rev-parse HEAD)"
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

# The fork's history contains an unrelated-history merge (the repo scaffold).
# Rebase only the fork-authored commits after that fork-point merge, so the
# scaffold is not replayed as a patch. Walk the first-parent chain back to
# the first commit whose first parent is already in upstream history.
FORK_POINT=""
for c in $(git rev-list --first-parent HEAD); do
  p="$(git rev-parse -q --verify "${c}^1" 2>/dev/null || true)"
  if [ -n "$p" ] && git merge-base --is-ancestor "$p" "$UPSTREAM_SHA" 2>/dev/null; then
    FORK_POINT="$c"
    break
  fi
done
[ -n "$FORK_POINT" ] || FORK_POINT="$(git merge-base HEAD "$UPSTREAM_SHA")"

if git rebase --onto "$UPSTREAM_SHA" "$FORK_POINT" 2>/tmp/sync-rebase.err; then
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

# Rebase conflicted: report and exit 1 without aborting.
mkdir -p "$CONFLICT_DIR"
CONFLICTS="$(git diff --name-only --diff-filter=U)"
REPORT="${CONFLICT_DIR}/conflicts-${SHORT}.md"
{
  echo "# Sync conflict report — upstream ${SHORT}"
  echo
  echo "- Rebase base: \`$(git rev-parse --short HEAD)\`"
  echo "- Upstream: \`${UPSTREAM_SHA}\`"
  echo "- Rebase is left in progress; resolve, then \`git rebase --continue\`."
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
echo "sync: rebase conflicted in ${conflict_count} file(s):" >&2
echo "$CONFLICTS" | sed 's/^/  ⚠ /' >&2
echo "sync: conflict report written to ${REPORT}; rebase left in progress" >&2
exit 1
