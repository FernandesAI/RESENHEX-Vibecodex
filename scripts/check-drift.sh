#!/usr/bin/env bash
# Report divergence between this fork and BaaRai/ARTEX:main.
#
# Usage:
#   scripts/check-drift.sh           print the drift table, exit 0/1
#   scripts/check-drift.sh --report  additionally write docs/sync/drift-<sha>.md
#
# Absorbed-baseline drift (issue #11): the fork is measured against the last
# upstream commit it actually absorbed — `git merge-base HEAD <tip>` — not
# against the live tip. Two tiers:
#
#   fidelity (enforced, exit 1): fork differs from the absorbed baseline
#     outside scripts/drift-allowlist.txt. A fork-side bug.
#   currency (informational, never fails): upstream published commits in
#     `absorbed..tip`. Normal state between syncs; run make sync-upstream.
#
# Without this, main's sync-check flapped red whenever upstream moved
# between a sync PR's creation and its merge (PRs #2, #3, #4, #6).
#
# Exit code: 0 when no fidelity drift outside the allowlist, 1 otherwise.
#
# Mechanical renames from FORK-001 (docs/migration.md) are normalized before
# comparison: the Go module path, cmd/artex -> cmd/resenhex-vibecodex, and
# the /out + /app binary paths compare equal on both sides.
set -euo pipefail

UPSTREAM_URL="${UPSTREAM_URL:-https://github.com/BaaRai/ARTEX.git}"
UPSTREAM_REF="${UPSTREAM_REF:-main}"
ALLOWLIST="scripts/drift-allowlist.txt"
REPORT_DIR="docs/sync"
PENDING_SUBJECTS=10

REPORT=0
for arg in "$@"; do
  case "$arg" in
    --report) REPORT=1 ;;
    *) echo "drift: unknown argument: $arg (usage: check-drift.sh [--report])" >&2; exit 2 ;;
  esac
done

# Normalize FORK-001's mechanical renames so they do not count as drift.
normalize() {
  sed -e 's|github\.com/Autumn-27/artex|@@MODULE@@|g' \
      -e 's|github\.com/FernandesAI/RESENHEX-Vibecodex|@@MODULE@@|g' \
      -e 's|cmd/artex|@@CMD@@|g' \
      -e 's|cmd/resenhex-vibecodex|@@CMD@@|g' \
      -e 's|/out/artex|@@BIN@@|g' \
      -e 's|/out/resenhex-vibecodex|@@BIN@@|g' \
      -e 's|/app/artex|@@BIN@@|g' \
      -e 's|/app/resenhex-vibecodex|@@BIN@@|g'
}

match_allowlist() {
  local path="$1" pat
  while IFS= read -r pat; do
    case "$pat" in ''|'#'*) continue ;; esac
    # shellcheck disable=SC2254
    case "$path" in $pat) return 0 ;; esac
  done < "$ALLOWLIST"
  return 1
}

if git remote get-url upstream >/dev/null 2>&1; then
  git fetch upstream "$UPSTREAM_REF" >/dev/null 2>&1
else
  git fetch "$UPSTREAM_URL" "$UPSTREAM_REF" >/dev/null 2>&1
fi
UPSTREAM_SHA="$(git rev-parse FETCH_HEAD)"
SHORT="$(printf '%s' "$UPSTREAM_SHA" | cut -c1-8)"

# Absorbed baseline: the last upstream commit already merged into this
# history. Falls back to the tip only if the graph is unavailable (e.g. a
# shallow clone), which degrades to the pre-ABD behavior.
ABSORBED="$(git merge-base HEAD "$UPSTREAM_SHA" 2>/dev/null || true)"
if [ -z "$ABSORBED" ]; then
  echo "drift: warning: merge-base unavailable (shallow clone?); comparing against the tip" >&2
  ABSORBED="$UPSTREAM_SHA"
fi
ABSORBED_SHORT="$(printf '%s' "$ABSORBED" | cut -c1-8)"
FORK_SHORT="$(git rev-parse --short HEAD)"

base_files="$(git ls-tree -r --name-only "$ABSORBED" | sort)"
fork_files="$(git ls-files | sort)"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# content_equal <fork-path> <upstream-path>: equality after rename
# normalization. Both must exist in their respective trees. For Go files,
# fall back to gofmt-normalized comparison so that import realignment from
# the longer module path (docs/migration.md) is not counted as drift.
content_equal() {
  git show "HEAD:$1" 2>/dev/null | normalize > "$tmp/fork" || return 2
  git show "$ABSORBED:$2" 2>/dev/null | normalize > "$tmp/up" || return 2
  cmp -s "$tmp/fork" "$tmp/up" && return 0
  case "$1" in
    *.go)
      gofmt "$tmp/fork" > "$tmp/fork.f" 2>/dev/null || return 1
      gofmt "$tmp/up" > "$tmp/up.f" 2>/dev/null || return 1
      cmp -s "$tmp/fork.f" "$tmp/up.f"
      ;;
    *)
      return 1
      ;;
  esac
}

drift=0
report="$tmp/report"
: > "$report"

echo "drift: fork ${FORK_SHORT} vs absorbed ${ABSORBED_SHORT} (upstream tip ${SHORT})"
echo

echo "## Changed in both (vs absorbed ${ABSORBED_SHORT})"
changed="$(git diff --no-renames --numstat "$ABSORBED" HEAD | awk -F'\t' '{print $3}')"
if [ -z "$changed" ]; then
  echo "  (none)"
  echo "(none)" >> "$report"
fi
for f in $changed; do
  if ! git cat-file -e "$ABSORBED:$f" 2>/dev/null || ! git cat-file -e "HEAD:$f" 2>/dev/null; then
    echo "  → $f (renamed or removed on one side)"
    echo "- $f (renamed or removed on one side)" >> "$report"
    continue
  fi
  if match_allowlist "$f"; then
    line="  ✓ $f (allowlisted)"
  elif content_equal "$f" "$f"; then
    line="  ✓ $f (rename-equivalent)"
  else
    a="$(git diff --no-renames --numstat "$ABSORBED" HEAD | awk -F'\t' -v p="$f" '$3==p{print "+"$1" -"$2}')"
    line="  ⚠ drift $f ($a vs absorbed baseline)"
    drift=$((drift + 1))
  fi
  echo "$line"
  echo "- $line" >> "$report"
done

echo
echo "## Upstream pending (${ABSORBED_SHORT}..${SHORT}, absorb via make sync-upstream)"
pending_count="$(git rev-list --count "$ABSORBED..$UPSTREAM_SHA")"
if [ "$pending_count" -eq 0 ]; then
  echo "  (none — fork is current with upstream)"
  echo "(none)" >> "$report"
else
  echo "  ${pending_count} commit(s) not yet absorbed (informational, never fails):"
  git log --format='    %h %s' "$ABSORBED..$UPSTREAM_SHA" | head -n "$PENDING_SUBJECTS"
  if [ "$pending_count" -gt "$PENDING_SUBJECTS" ]; then
    echo "    … and $((pending_count - PENDING_SUBJECTS)) more"
  fi
  pending_files="$(git diff --name-only "$ABSORBED" "$UPSTREAM_SHA" | wc -l | tr -d ' ')"
  echo "  ${pending_files} file(s) affected; run: make sync-upstream"
  {
    echo "${pending_count} upstream commit(s) pending:"
    git log --format='- %h %s' "$ABSORBED..$UPSTREAM_SHA" | head -n "$PENDING_SUBJECTS"
    echo "${pending_files} file(s) affected; run: make sync-upstream"
  } >> "$report"
fi

echo
echo "## Fork new"
fork_new="$(comm -13 <(printf '%s\n' "$base_files") <(printf '%s\n' "$fork_files"))"
if [ -z "$fork_new" ]; then
  echo "  (none)"
  echo "(none)" >> "$report"
fi
for f in $fork_new; do
  if match_allowlist "$f"; then
    echo "  ✓ $f (fork-only, allowlisted)"
    echo "- ✓ $f (fork-only, allowlisted)" >> "$report"
  else
    echo "  ⚠ drift $f (fork-only, not in allowlist)"
    echo "- ⚠ drift $f (fork-only, not in allowlist)" >> "$report"
    drift=$((drift + 1))
  fi
done

echo
if [ "$drift" -eq 0 ]; then
  echo "upstream: ${SHORT} | absorbed: ${ABSORBED_SHORT} | pending: ${pending_count} commit(s) | drift: none"
else
  echo "upstream: ${SHORT} | absorbed: ${ABSORBED_SHORT} | pending: ${pending_count} commit(s) | drift: ${drift} file(s) outside the allowlist"
fi

if [ "$REPORT" -eq 1 ]; then
  mkdir -p "$REPORT_DIR"
  out="${REPORT_DIR}/drift-${FORK_SHORT}.md"
  {
    echo "# Drift report — fork ${FORK_SHORT} vs absorbed ${ABSORBED_SHORT} (upstream tip ${SHORT})"
    echo
    cat "$report"
    echo
    echo "upstream: ${SHORT} | absorbed: ${ABSORBED_SHORT} | pending: ${pending_count} commit(s) | drift: ${drift} file(s) outside the allowlist"
  } > "$out"
  echo "drift: report written to ${out}"
fi

[ "$drift" -eq 0 ]
