#!/usr/bin/env bash
# Candidate selection + merge loop for the autonomous merge bot
# (.github/workflows/automerge.yml). Guard logic lives in
# scripts/automerge-guard.sh; this file only picks candidates, merges on a
# green guard, and leaves receipts/refusal notices.
#
# Environment: GH_TOKEN, REPO, RUN_URL, CANDIDATES (optional pr_number from
# workflow_dispatch), TRIGGER_PR_BRANCH (head branch on workflow_run).
set -euo pipefail

if [ -z "${REPO:-}" ] || [ -z "${GH_TOKEN:-}" ]; then
  echo "automerge-sweep: REPO and GH_TOKEN are required" >&2
  exit 1
fi

receipt_body() {
  printf '<!-- automerge:receipt:%s -->\nMerged autonomously: `%s`, ci.yml green on that sha, all guards passed.\nReceipt run: %s\nPaused this? Add the `hold` label before the next push.\n' "$1" "$1" "${RUN_URL:-}"
}

refusal_body() {
  printf '<!-- automerge:refused:%s -->\nAutonomous merge refused: %s\n' "$1" "$2"
}

comment_once() {
  local pr="$1" body="$2" marker="$3"
  if gh pr view "$pr" --repo "$REPO" --json comments --jq '.comments[].body' 2>/dev/null | grep -qF "$marker"; then
    return 0
  fi
  gh pr comment "$pr" --repo "$REPO" --body "$body" >/dev/null
}

if [ "${TRIGGER_PR_BRANCH:-}" ]; then
  candidates="$(gh pr list --repo "$REPO" --state open --head "$TRIGGER_PR_BRANCH" --json number --jq '.[].number')"
elif [ "${CANDIDATES:-}" ]; then
  candidates="$CANDIDATES"
else
  candidates="$(gh pr list --repo "$REPO" --state open --json number,isDraft --jq '.[] | select(.isDraft | not) | .number')"
fi

merged_any=0
for pr in $candidates; do
  sha="$(gh pr view "$pr" --repo "$REPO" --json headRefOid --jq .headRefOid 2>/dev/null)" || continue
  echo "== PR #$pr @ ${sha:0:8}"

  if bash scripts/automerge-guard.sh "$pr" "$sha"; then
    gh pr merge "$pr" --repo "$REPO" --merge --delete-branch
    comment_once "$pr" "$(receipt_body "$sha")" "automerge:receipt:${sha}"
    echo "automerge-sweep: merged PR #$pr at ${sha:0:8}"
    merged_any=1
    continue
  fi

  # A PR whose CI failed gets a one-time notice; every other refusal
  # (draft, hold, sha moved, conflicts, drift) is a normal state and stays
  # out of the comment thread.
  reason="$(bash scripts/automerge-guard.sh "$pr" "$sha" 2>&1 || true)"
  case "$reason" in
    *"concluded '"*|*"no ci.yml run found"*)
      comment_once "$pr" "$(refusal_body "$sha" "$reason")" "automerge:refused:${sha}"
      echo "automerge-sweep: PR #$pr refused (notified): $reason"
      ;;
    *)
      echo "automerge-sweep: PR #$pr refused (quiet): $reason"
      ;;
  esac
done

[ "$merged_any" -eq 1 ] || echo "automerge-sweep: nothing to merge"
