#!/usr/bin/env bash
# Report divergence between this fork and BaaRai/ARTEX:main.
#
# Usage:
#   scripts/check-drift.sh           print the drift table, exit 0/1
#   scripts/check-drift.sh --report  additionally write docs/sync/drift-<sha>.md
#
# Exit code: 0 when no drift outside scripts/drift-allowlist.txt,
# 1 when any file outside the allowlist differs from upstream.
#
# Mechanical renames from FORK-001 (docs/migration.md) are normalized before
# comparison: the Go module path, cmd/artex -> cmd/resenhex-vibecodex, and
# the /out + /app binary paths compare equal on both sides.
set -euo pipefail

UPSTREAM_URL="${UPSTREAM_URL:-https://github.com/BaaRai/ARTEX.git}"
UPSTREAM_REF="${UPSTREAM_REF:-main}"
ALLOWLIST="scripts/drift-allowlist.txt"
REPORT_DIR="docs/sync"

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

upstream_files="$(git ls-tree -r --name-only "$UPSTREAM_SHA" | sort)"
fork_files="$(git ls-files | sort)"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# content_equal <fork-path> <upstream-path>: equality after rename
# normalization. Both must exist in their respective trees. For Go files,
# fall back to gofmt-normalized comparison so that import realignment from
# the longer module path (docs/migration.md) is not counted as drift.
content_equal() {
  git show "HEAD:$1" 2>/dev/null | normalize > "$tmp/fork" || return 2
  git show "$UPSTREAM_SHA:$2" 2>/dev/null | normalize > "$tmp/up" || return 2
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

echo "drift: fork $(git rev-parse --short HEAD) vs upstream ${SHORT}"
echo

echo "## Changed in both"
changed="$(git diff --no-renames --numstat "$UPSTREAM_SHA" HEAD | awk -F'\t' '{print $3}')"
if [ -z "$changed" ]; then
  echo "  (none)"
  echo "(none)" >> "$report"
fi
for f in $changed; do
  if ! git cat-file -e "$UPSTREAM_SHA:$f" 2>/dev/null || ! git cat-file -e "HEAD:$f" 2>/dev/null; then
    echo "  → $f (renamed or removed on one side)"
    echo "- $f (renamed or removed on one side)" >> "$report"
    continue
  fi
  if match_allowlist "$f"; then
    line="  ✓ $f (allowlisted)"
  elif content_equal "$f" "$f"; then
    line="  ✓ $f (rename-equivalent)"
  else
    a="$(git diff --no-renames --numstat "$UPSTREAM_SHA" HEAD | awk -F'\t' -v p="$f" '$3==p{print "+"$1" -"$2}')"
    line="  ⚠ drift $f ($a vs upstream)"
    drift=$((drift + 1))
  fi
  echo "$line"
  echo "- $line" >> "$report"
done

echo
echo "## Upstream new (absorb via make sync-upstream)"
upstream_new="$(comm -23 <(printf '%s\n' "$upstream_files") <(printf '%s\n' "$fork_files"))"
if [ -z "$upstream_new" ]; then
  echo "  (none)"
  echo "(none)" >> "$report"
fi
for f in $upstream_new; do
  note=""
  case "$f" in
    cmd/artex/*)
      alt="cmd/resenhex-vibecodex/${f#cmd/artex/}"
      [ -n "$(git ls-files "$alt")" ] && note=" (renamed to $alt)"
      ;;
  esac
  echo "  $f$note"
  echo "- $f$note" >> "$report"
done

echo
echo "## Fork new"
fork_new="$(comm -13 <(printf '%s\n' "$upstream_files") <(printf '%s\n' "$fork_files"))"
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
  echo "upstream: ${SHORT} | drift: none"
else
  echo "upstream: ${SHORT} | drift: ${drift} file(s) outside the allowlist"
fi

if [ "$REPORT" -eq 1 ]; then
  mkdir -p "$REPORT_DIR"
  out="${REPORT_DIR}/drift-${SHORT}.md"
  {
    echo "# Drift report — fork $(git rev-parse --short HEAD) vs upstream ${SHORT}"
    echo
    cat "$report"
    echo
    echo "upstream: ${SHORT} | drift: ${drift} file(s) outside the allowlist"
  } > "$out"
  echo "drift: report written to ${out}"
fi

[ "$drift" -eq 0 ]
