#!/usr/bin/env bash
# Guards for the autonomous merge bot (.github/workflows/automerge.yml).
#
# Usage: scripts/automerge-guard.sh <pr-number> <expected-head-sha>
#
# A PR is merged autonomously only when ALL of the following hold:
#   1. The PR is open, not a draft, and targets main.
#   2. The author is the repo owner, a member, or a collaborator, or the
#      head branch is a dependabot branch (dependabot/* — trusted dependency
#      bot; every other guard still applies).
#   3. The head sha equals the expected sha (the sha a CI run validated);
#      anything pushed after that run is not merged until its own run is
#      green.
#   4. The latest ci.yml run on that head sha concluded success.
#   5. The `hold` label is absent — the operator's per-PR kill switch.
#   6. scripts/check-drift.sh passes (no fidelity drift outside the
#      allowlist).
#   7. The PR is mergeable (no conflicts).
#
# Sync PRs (sync/upstream-*) merge under the same guards: the operator
# promoted them to the autonomous tier (S4-equivalent), recorded in
# docs/automerge.md. Deleting this workflow, or holding the label, restores
# the human gate.
#
# Exit 0 = merge may proceed; exit 1 = refuse (reason printed).
set -euo pipefail

PR="${1:?usage: automerge-guard.sh <pr-number> <expected-head-sha>}"
EXPECTED_SHA="${2:?usage: automerge-guard.sh <pr-number> <expected-head-sha>}"
REPO="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY required}"

die() { echo "automerge-guard: REFUSED: $*" >&2; exit 1; }

pr_json="$(gh pr view "$PR" --repo "$REPO" \
  --json state,isDraft,baseRefName,headRefName,headRefOid,labels,mergeable 2>/dev/null)" ||
  die "cannot read PR #$PR"

jget() { printf '%s' "$pr_json" | jq -r ".$1"; }

# 1. State, draft, base.
[ "$(jget state)" = "OPEN" ] || die "PR #$PR is not open (state: $(jget state))"
[ "$(jget isDraft)" = "false" ] || die "PR #$PR is a draft"
[ "$(jget baseRefName)" = "main" ] || die "PR #$PR targets '$(jget baseRefName)', not main"

# 2. Author (or trusted bot branch).
head_branch="$(jget headRefName)"
author_assoc="$(gh pr view "$PR" --repo "$REPO" --json author --jq '.authorAssociation')"
case "$author_assoc" in
  OWNER|MEMBER|COLLABORATOR) ;;
  *)
    case "$head_branch" in
      dependabot/*) : ;; # dependabot tier: branch-trusted, all other guards still apply
      *) die "author association is '$author_assoc'; only owner/member/collaborator PRs (or dependabot/* branches) merge autonomously" ;;
    esac ;;
esac

# 3. Head sha must be exactly what CI validated.
head_sha="$(jget headRefOid)"
[ "$head_sha" = "$EXPECTED_SHA" ] ||
  die "head sha moved since the CI run (expected ${EXPECTED_SHA:0:8}, is ${head_sha:0:8}); waiting for the new run"

# 5. Operator kill switch.
labels="$(jget labels | jq -r '.[].name')"
if printf '%s\n' "$labels" | grep -qx "hold"; then
  die "PR #$PR carries the 'hold' label (operator kill switch)"
fi

# 4. CI on that exact sha.
ci_run="$(gh run list --repo "$REPO" --workflow ci.yml --branch "$head_branch" \
  --limit 20 --json conclusion,headSha \
  --jq "[.[] | select(.headSha == \"$EXPECTED_SHA\")][0] // empty")"
[ -n "$ci_run" ] || die "no ci.yml run found for head sha ${EXPECTED_SHA:0:8}"
ci_conclusion="$(printf '%s' "$ci_run" | jq -r '.conclusion')"
[ "$ci_conclusion" = "success" ] || die "ci.yml on ${EXPECTED_SHA:0:8} concluded '$ci_conclusion', not success"

# 6. Drift enforcement (ABD fidelity gate).
bash scripts/check-drift.sh >/dev/null || die "check-drift failed; fix drift outside the allowlist first"

# 7. Mergeability. GitHub reports UNKNOWN transiently right after another
# PR moved main (observed on PR #18, issue #25); re-query once after a
# short wait before refusing.
mergeable="$(jget mergeable)"
if [ "$mergeable" != "MERGEABLE" ]; then
  sleep 30
  pr_json="$(gh pr view "$PR" --repo "$REPO" \
    --json state,isDraft,baseRefName,headRefName,headRefOid,labels,mergeable 2>/dev/null)" || \
    die "PR #$PR vanished while re-checking mergeability"
  mergeable="$(printf '%s' "$pr_json" | jq -r .mergeable)"
  head_sha="$(printf '%s' "$pr_json" | jq -r .headRefOid)"
  [ "$head_sha" = "$EXPECTED_SHA" ] || die "PR #$PR head moved to ${head_sha:0:8} while re-checking mergeability"
fi
[ "$mergeable" = "MERGEABLE" ] || die "PR #$PR is not mergeable (state: $mergeable)"

echo "automerge-guard: all guards passed for PR #$PR at ${head_sha:0:8}"
