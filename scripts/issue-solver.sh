#!/usr/bin/env bash
# Verified Closure (VC) solver — evidence-gated auto-solve & close for issues.
# See docs/solver/README.md for the manifest format and closure policy.
#
# Usage:
#   scripts/issue-solver.sh <pr-number>     solve the issues a merged PR references
#   scripts/issue-solver.sh --guard [days]  re-verify issues closed within <days> (default 7)
#   scripts/issue-solver.sh --dry-run ...   print the actions; change nothing
#
# An issue participates only if it carries a machine-readable acceptance
# manifest: a fenced ```ac block in the issue body, or the repo file
# .github/issue-manifests/issue-<n>.yml. Every criterion is a command run on
# the merge commit (PR mode) or on current main (guard mode). The issue is
# closed as Done only when every criterion passes; otherwise it is left open
# (or reopened) with the failing evidence attached.
set -euo pipefail

REPO="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY required}"
DRY=0
MODE=pr
ARG=""
for a in "$@"; do
  case "$a" in
    --dry-run) DRY=1 ;;
    --guard) MODE=guard ;;
    *) ARG="$a" ;;
  esac
done

die() { echo "issue-solver: $*" >&2; exit 1; }
note() { echo "issue-solver: $*"; }

if [ "$DRY" -eq 1 ]; then
  act() { echo "issue-solver: [dry-run] $*"; }
else
  act() { "$@"; }
fi

EVID_DIR="docs/solver"
if [ "$DRY" -eq 1 ]; then EVID_DIR="$(mktemp -d)"; else mkdir -p "$EVID_DIR"; fi

# ensure_label <name> <color> <description>
ensure_label() {
  [ "$DRY" -eq 1 ] && { echo "issue-solver: [dry-run] ensure label $1"; return 0; }
  gh label create "$1" --repo "$REPO" --color "$2" --description "$3" >/dev/null 2>&1 || true
}

# parse_manifest <source-file> -> lines "id<TAB>check<TAB>expect"
parse_manifest() {
  python3 - "$1" <<'PYEOF'
import re, sys

try:
    import yaml
except ImportError:
    sys.exit("issue-solver: PyYAML is required to parse manifests")

src = open(sys.argv[1]).read()
m = re.search(r"```ac\n(.*?)```", src, re.S)
text = m.group(1) if m else src
try:
    data = yaml.safe_load(text)
except Exception as e:
    sys.exit(f"issue-solver: manifest is not valid YAML: {e}")
if isinstance(data, dict):
    data = data.get("criteria", None)
if not isinstance(data, list) or not data:
    sys.exit("issue-solver: manifest must be a non-empty list of criteria (or a 'criteria:' list)")
for c in data:
    if not isinstance(c, dict) or "id" not in c or "check" not in c:
        sys.exit("issue-solver: each criterion needs 'id' and 'check'")
    print(f"{c['id']}\t{c['check']}\t{c.get('expect', 'exit 0')}")
PYEOF
}

# run_criterion <check> <expect> <outfile>; returns 0 on pass
run_criterion() {
  local check="$1" expect="$2" out="$3" rc=0
  timeout 300 bash -c "$check" >"$out" 2>&1 || rc=$?
  local want
  case "$expect" in
    "exit 0") [ "$rc" -eq 0 ] ;;
    equals\ *)
      want="${expect#equals }"
      [ "$(tail -n1 "$out" | tr -d '[:space:]')" = "$(printf '%s' "$want" | tr -d '[:space:]')" ] ;;
    contains\ *)
      want="${expect#contains }"
      grep -qF -- "$want" "$out" ;;
    *)
      note "unknown expect form: $expect (use 'exit 0', 'equals X', 'contains X')"
      return 1 ;;
  esac
}

# emit_solution <issue> <pr-desc> <evidence-file> <all-passed>  -> comment body on stdout
emit_solution() {
  local issue="$1" pr_desc="$2" evid="$3" all_passed="$4"
  {
    echo "## Solution — issue-solver"
    echo
    echo "- Resolved by: $pr_desc"
    echo "- Verified on commit: \`$(git rev-parse --short HEAD)\`"
    echo
    if [ "$all_passed" -eq 1 ]; then
      echo "All acceptance criteria pass against the merge commit. Closing as **Done**."
    else
      echo "⚠ Not all acceptance criteria pass. **Not closing** — see failing rows below"
      echo "(`no unverifiable done`: closure requires every criterion to hold on evidence)."
    fi
    echo
    echo "<details><summary>Evidence</summary>"
    echo
    cat "$evid"
    echo
    echo "</details>"
  }
}

# solve_issue <issue-number> <pr-desc>
solve_issue() {
  local n="$1" pr_desc="$2"
  local state body
  state="$(gh issue view "$n" --repo "$REPO" --json state --jq .state 2>/dev/null)" || {
    note "#$n is not an issue (PR or missing); skipping"; return 0; }
  body="$(gh issue view "$n" --repo "$REPO" --json body --jq .body)"

  local manifest_src=""
  if printf '%s' "$body" | grep -q '```ac'; then
    manifest_src="body"
  elif [ -f ".github/issue-manifests/issue-${n}.yml" ]; then
    manifest_src=".github/issue-manifests/issue-${n}.yml"
  else
    note "#$n has no acceptance manifest; leaving it to manual closure"
    return 0
  fi

  local tmp_manifest
  tmp_manifest="$(mktemp)"
  if [ "$manifest_src" = "body" ]; then
    printf '%s' "$body" > "$tmp_manifest"
  else
    cp ".github/issue-manifests/issue-${n}.yml" "$tmp_manifest"
  fi

  local parsed
  parsed="$(parse_manifest "$tmp_manifest")" || { note "$parsed"; return 1; }

  local evid="$EVID_DIR/evidence-${n}-$(git rev-parse --short HEAD).md"
  {
    echo "# Evidence — issue #$n @ $(git rev-parse HEAD)"
    echo
    echo "| criterion | check | result | output (tail) |"
    echo "|---|---|---|---|"
  } > "$evid"

  local all_passed=1 id check expect out rc
  while IFS=$'\t' read -r id check expect; do
    [ -n "$id" ] || continue
    out="$(mktemp)"
    rc=0
    run_criterion "$check" "$expect" "$out" || rc=1
    if [ "$rc" -eq 0 ]; then
      echo "| $id | \`$(printf '%s' "$check" | sed 's/|/\\|/g')\` | ✅ pass | $(tail -n1 "$out" | head -c 120) |" >> "$evid"
    else
      all_passed=0
      echo "| $id | \`$(printf '%s' "$check" | sed 's/|/\\|/g')\` | ❌ FAIL (rc=$rc) | $(tail -n1 "$out" | head -c 120) |" >> "$evid"
    fi
  done <<< "$parsed"

  note "#$n: manifest evaluated, all_passed=$all_passed (evidence: $evid)"
  [ "$DRY" -eq 1 ] && { emit_solution "$n" "$pr_desc" "$evid" "$all_passed" | sed 's/^/  [dry-run comment] /'; return 0; }

  local comment
  comment="$(mktemp)"
  emit_solution "$n" "$pr_desc" "$evid" "$all_passed" > "$comment"

  if [ "$all_passed" -eq 1 ]; then
    ensure_label "solved-verified" "0e8a16" "Closed by issue-solver against evidence"
    act gh issue comment "$n" --repo "$REPO" --body-file "$comment"
    act gh issue edit "$n" --repo "$REPO" --add-label solved-verified
    if [ "$state" = "open" ]; then
      act gh issue close "$n" --repo "$REPO" --reason completed
      note "#$n: closed as Done (solved-verified)"
    else
      note "#$n: already closed; verification evidence posted"
    fi
  else
    ensure_label "closure-blocked" "d93f0b" "Issue-solver could not verify all criteria"
    act gh issue comment "$n" --repo "$REPO" --body-file "$comment"
    act gh issue edit "$n" --repo "$REPO" --add-label closure-blocked
    if [ "$state" != "open" ]; then
      act gh issue reopen "$n" --repo "$REPO"
      note "#$n: REOPENED — criteria no longer hold on $(git rev-parse --short HEAD)"
    else
      note "#$n: left open — closure blocked by failing criteria"
    fi
  fi
}

pr_mode() {
  local pr="${ARG:?usage: issue-solver.sh <pr-number>}"
  gh pr view "$pr" --repo "$REPO" --json state --jq .state | grep -q MERGED \
    || die "PR #$pr is not merged; solving runs on merge"
  local body title sha files
  body="$(gh pr view "$pr" --repo "$REPO" --json body --jq '.body // ""')"
  title="$(gh pr view "$pr" --repo "$REPO" --json title --jq .title)"
  sha="$(gh pr view "$pr" --repo "$REPO" --json mergeCommit --jq .mergeCommit.oid)"
  local pr_desc="PR #$pr — ${title} (merged \`${sha:0:8}\`)"

  local issues
  issues="$(printf '%s' "$body" | grep -oE '#[0-9]+' | grep -oE '[0-9]+' | sort -un || true)"
  [ -n "$issues" ] || { note "PR #$pr references no issues; nothing to solve"; return 0; }
  note "PR #$pr references: $(printf '%s ' $issues)"
  local n
  for n in $issues; do
    solve_issue "$n" "$pr_desc"
  done
}

guard_mode() {
  local days="${ARG:-7}"
  note "guard: re-verifying issues closed within the last ${days} day(s)"
  local recent
  recent="$(gh issue list --repo "$REPO" --state closed --label solved-verified \
    --json number --jq '.[].number' 2>/dev/null || true)"
  [ -n "$recent" ] || { note "guard: no solved-verified closures to re-verify"; return 0; }
  local n closed_at cutoff
  cutoff="$(date -u -d "-${days} days" +%s 2>/dev/null || date -u -v-${days}d +%s 2>/dev/null)"
  for n in $recent; do
    closed_at="$(gh issue view "$n" --repo "$REPO" --json closedAt --jq .closedAt)"
    [ "$(date -u -d "$closed_at" +%s 2>/dev/null)" -ge "$cutoff" ] || continue
    note "guard: re-verifying #$n (closed $closed_at)"
    solve_issue "$n" "reopen guard (scheduled re-verification)"
  done
}

case "$MODE" in
  pr) pr_mode ;;
  guard) guard_mode ;;
esac
note "done (mode=$MODE dry_run=$DRY)"
