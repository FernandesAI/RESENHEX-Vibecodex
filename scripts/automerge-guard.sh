#!/usr/bin/env bash
# Guards for the label-gated auto-merge workflow (.github/workflows/automerge.yml).
#
# Usage: scripts/automerge-guard.sh <pr-number>
#
# A PR may enable GitHub auto-merge only when ALL of the following hold:
#   1. The `automerge` label is present (the workflow only runs on it).
#   2. The PR targets main and was opened by the repo owner or a collaborator.
#   3. It is not a sync PR (sync/upstream-* branches are human-gated by policy,
#      see docs/sync/README.md).
#   4. Every changed file is fork-owned (the Tier-A list below), OR the
#      `operator-approved` label is present for capability/engine changes.
#   5. scripts/check-drift.sh passes (no drift outside the allowlist).
#   6. The PR is currently mergeable (no conflicts).
#
# Exit 0 = auto-merge may be enabled; exit 1 = refuse (reason printed).
set -euo pipefail

PR="${1:?usage: automerge-guard.sh <pr-number>}"
REPO="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY required}"

die() { echo "automerge-guard: REFUSED: $*" >&2; exit 1; }

view() { gh pr view "$PR" --repo "$REPO" --json "$1" -q ".$1"; }

# 2. Target and author.
[ "$(view baseRefName)" = "main" ] || die "base branch is not main"
author_assoc="$(gh pr view "$PR" --repo "$REPO" --json author --jq '.authorAssociation')"
case "$author_assoc" in
  OWNER|MEMBER|COLLABORATOR) ;;
  *) die "author association is '$author_assoc'; only owner/member/collaborator PRs auto-merge" ;;
esac

# 1 + 4 (operator escape hatch).
labels="$(gh pr view "$PR" --repo "$REPO" --json labels --jq '.labels[].name')"
has_label() { printf '%s\n' "$labels" | grep -qx "$1"; }
has_label automerge || die "missing 'automerge' label"

# 3. Sync PRs are always human-gated.
head_branch="$(view headRefName)"
case "$head_branch" in
  sync/*) die "sync PRs (${head_branch}) are human-gated by policy (docs/sync/README.md)" ;;
esac

# 4. Path gate: Tier-A fork-owned paths, or explicit operator approval.
changed="$(gh pr view "$PR" --repo "$REPO" --json files --jq '.files[].path')"
tier_a='^(\.github/upstream-sync-template\.md|CONTRIBUTING\.md|Makefile|README\.md|ROADMAP\.md|docs/.*|scripts/.*|skills/.*|\.env\.example)$'
operator_blessed=0
if has_label operator-approved; then operator_blessed=1; fi
for f in $changed; do
  if printf '%s\n' "$f" | grep -Eq "$tier_a"; then
    continue
  fi
  if [ "$operator_blessed" -eq 1 ]; then
    echo "automerge-guard: '$f' is outside Tier-A; allowed by 'operator-approved'"
    continue
  fi
  die "'$f' is outside Tier-A (fork-owned docs/scripts/skills). Engine, db, config, workflow and internal/vibecodex changes need the 'operator-approved' label from a human."
done

# 5. Drift enforcement.
bash scripts/check-drift.sh >/dev/null || die "check-drift failed; fix drift outside the allowlist first"

# 6. Mergeability.
mergeable="$(gh pr view "$PR" --repo "$REPO" --json mergeable --jq '.mergeable')"
[ "$mergeable" = "MERGEABLE" ] || die "PR is not mergeable (state: $mergeable)"

echo "automerge-guard: all guards passed; enabling auto-merge (merge commit) for PR #${PR}"
