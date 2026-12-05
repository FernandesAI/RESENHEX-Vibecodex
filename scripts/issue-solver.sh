#!/usr/bin/env bash
# Verified Closure (VC) solver — evidence-gated auto-solve & close for issues.
# See docs/solver/README.md for the manifest format and closure policy.
#
# Usage:
#   scripts/issue-solver.sh <pr-number>     solve the issues a merged PR references
#   scripts/issue-solver.sh --guard [days]  re-verify issues closed within <days> (default 7)
#   scripts/issue-solver.sh --dry-run ...   print the actions; change nothing
#
# v2 hardening (the closure-blocked incidents of the first live run):
#   - A fenced ```ac block in an issue body is INERT unless it is declared
#     live by a preceding <!-- ac-manifest --> marker. Documentation examples
#     cannot become live manifests by accident.
#   - A manifest may declare `prereq:` (a command). If the prereq fails the
#     manifest is DORMANT: the issue is neither closed nor labeled
#     closure-blocked; a stale closure-blocked label is removed and an
#     auto-closed issue is reopened silently. Dormant ≠ failing.
#   - An operator may waive one criterion (workflow_dispatch inputs); the
#     waiver is recorded in the evidence. No permanent deadlocks.
#   - Solution comments are updated in place (hidden marker) instead of
#     being posted again on every run.
#   - The guard strips solver-managed labels from issues that have no live
#     manifest: labels are solver output, not free decoration.
set -euo pipefail

REPO="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY required}"
DRY=0
MODE="pr"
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

COMMENT_MARKER='<!-- issue-solver:v2 -->'
HYGIENE_MARKER='<!-- issue-solver:hygiene -->'

ensure_label() {
  [ "$DRY" -eq 1 ] && { echo "issue-solver: [dry-run] ensure label $1"; return 0; }
  gh label create "$1" --repo "$REPO" --color "$2" --description "$3" >/dev/null 2>&1 || true
}

# issue_labels <n> -> newline-separated label names
issue_labels() {
  gh issue view "$1" --repo "$REPO" --json labels --jq '.labels[].name' 2>/dev/null || true
}

remove_label_if_present() {
  local n="$1" lbl="$2"
  issue_labels "$n" | grep -qx "$lbl" || return 0
  act gh issue edit "$n" --repo "$REPO" --remove-label "$lbl"
}

# parse_manifest <source-file> -> optional "PREREQ<TAB>cmd" line, then "id<TAB>check<TAB>expect" lines
parse_manifest() {
  python3 - "$1" <<'PYEOF'
import re, sys

try:
    import yaml
except ImportError:
    sys.exit("issue-solver: PyYAML is required to parse manifests")

src = open(sys.argv[1]).read()
m = re.search(r"<!--\s*ac-manifest\s*-->.*?```ac\n(.*?)```", src, re.S)
text = m.group(1) if m else src
try:
    data = yaml.safe_load(text)
except Exception as e:
    sys.exit(f"issue-solver: manifest is not valid YAML: {e}")
prereq = None
if isinstance(data, dict):
    prereq = data.get("prereq")
    data = data.get("criteria", None)
if not isinstance(data, list) or not data:
    sys.exit("issue-solver: manifest must be a non-empty list of criteria (or a 'criteria:' list)")
for c in data:
    if not isinstance(c, dict) or "id" not in c or "check" not in c:
        sys.exit("issue-solver: each criterion needs 'id' and 'check'")
    print(f"{c['id']}\t{c['check']}\t{c.get('expect', 'exit 0')}")
if prereq:
    print(f"PREREQ\t{prereq}\texit 0")
PYEOF
}

# run_criterion <check> <expect> <outfile> [timeout]; returns 0 on pass
run_criterion() {
  local check="$1" expect="$2" out="$3" tmo="${4:-300}" rc=0
  timeout "$tmo" bash -c "$check" >"$out" 2>&1 || rc=$?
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

# has_live_manifest <n> -> 0/1 (used by the guard's label hygiene)
has_live_manifest() {
  local n="$1" body
  body="$(gh issue view "$n" --repo "$REPO" --json body --jq '.body // ""' 2>/dev/null)" || return 1
  if printf '%s' "$body" | grep -q '<!-- ac-manifest -->'; then return 0; fi
  [ -f ".github/issue-manifests/issue-${n}.yml" ] && return 0
  return 1
}

# upsert_comment <issue> <body-file>: edit the last solver comment in place,
# or post a new one. Never spams duplicates across runs.
upsert_comment() {
  local n="$1" body_file="$2" cid json
  cid="$(gh issue view "$n" --repo "$REPO" --json comments \
    --jq ".comments | map(select(.body | contains(\"$COMMENT_MARKER\"))) | if length > 0 then .[-1].id else empty end" 2>/dev/null || true)"
  json="$(jq -Rs '{body: .}' "$body_file")"
  if [ -n "$cid" ]; then
    act gh api "repos/$REPO/issues/comments/$cid" -X PATCH --input "$json"
    note "#$n: updated solver comment $cid in place"
  else
    act gh issue comment "$n" --repo "$REPO" --body-file "$body_file"
  fi
}

# solve_issue <issue-number> <pr-desc>
solve_issue() {
  local n="$1" pr_desc="$2"
  local state body
  state="$(gh issue view "$n" --repo "$REPO" --json state --jq .state 2>/dev/null | tr '[:upper:]' '[:lower:]')" || {
    note "#$n is not an issue (PR or missing); skipping"; return 0; }
  body="$(gh issue view "$n" --repo "$REPO" --json body --jq .body)"

  local manifest_src=""
  if printf '%s' "$body" | grep -q '<!-- ac-manifest -->'; then
    manifest_src="body"
  elif [ -f ".github/issue-manifests/issue-${n}.yml" ]; then
    manifest_src="repo"
  else
    note "#$n has no live acceptance manifest; leaving it to manual closure"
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

  # Prereq line (always last, printed by parse_manifest when present).
  local prereq=""
  if printf '%s\n' "$parsed" | grep -q $'^PREREQ\t'; then
    prereq="$(printf '%s\n' "$parsed" | grep $'^PREREQ\t' | head -n1 | cut -f2)"
    parsed="$(printf '%s\n' "$parsed" | grep -v $'^PREREQ\t')"
  fi

  # Dormancy: prereq unmet means the fix this manifest verifies is not built
  # yet. Report quietly; never label, never fail.
  if [ -n "$prereq" ]; then
    local pout rc=0
    pout="$(mktemp)"
    run_criterion "$prereq" "exit 0" "$pout" 60 || rc=1
    if [ "$rc" -ne 0 ]; then
      note "#$n: manifest DORMANT (prereq unmet: $prereq)"
      remove_label_if_present "$n" "closure-blocked"
      if [ "$state" != "open" ]; then
        act gh issue reopen "$n" --repo "$REPO"
        note "#$n: reopened (was auto-closed by a PR that does not complete it yet)"
      fi
      return 0
    fi
  fi

  local evid
  evid="$EVID_DIR/evidence-${n}-$(git rev-parse --short HEAD).md"
  {
    echo "# Evidence — issue #$n @ $(git rev-parse HEAD)"
    echo
    echo "| criterion | check | result | output (tail) |"
    echo "|---|---|---|---|"
  } > "$evid"

  local all_passed=1 waived=0 id check expect out rc
  while IFS=$'\t' read -r id check expect; do
    [ -n "$id" ] || continue
    out="$(mktemp)"
    rc=0
    run_criterion "$check" "$expect" "$out" || rc=1
    if [ "$rc" -eq 0 ]; then
      echo "| $id | \`$(printf '%s' "$check" | sed 's/|/\\|/g')\` | ✅ pass | $(tail -n1 "$out" | head -c 120) |" >> "$evid"
    elif [ -n "${WAIVE_CRITERION:-}" ] && [ "$id" = "$WAIVE_CRITERION" ] && [ -n "${WAIVE_REASON:-}" ]; then
      waived=1
      echo "| $id | \`$(printf '%s' "$check" | sed 's/|/\\|/g')\` | ⏭ waived | operator: ${WAIVE_REASON} |" >> "$evid"
      note "#$n: criterion '$id' waived by operator: $WAIVE_REASON"
    else
      all_passed=0
      echo "| $id | \`$(printf '%s' "$check" | sed 's/|/\\|/g')\` | ❌ FAIL (rc=$rc) | $(tail -n1 "$out" | head -c 120) |" >> "$evid"
    fi
  done <<< "$parsed"

  note "#$n: manifest evaluated, all_passed=$all_passed (evidence: $evid)"

  local comment
  comment="$(mktemp)"
  {
    echo "$COMMENT_MARKER"
    echo
    echo "## Solution — issue-solver"
    echo
    echo "- Resolved by: $pr_desc"
    echo "- Verified on commit: \`$(git rev-parse --short HEAD)\`"
    [ "$waived" -eq 1 ] && echo "- ⏭ 1 criterion waived by operator (\`${WAIVE_CRITERION}\`): ${WAIVE_REASON}"
    echo
    if [ "$all_passed" -eq 1 ]; then
      echo "All acceptance criteria pass against the merge commit. Closing as **Done**."
    else
      echo "⚠ Not all acceptance criteria pass. **Not closing** — see failing rows below"
      echo "(\`no unverifiable done\`: closure requires every criterion to hold on evidence)."
    fi
    echo
    echo "<details><summary>Evidence</summary>"
    echo
    cat "$evid"
    echo
    echo "</details>"
  } > "$comment"

  if [ "$all_passed" -eq 1 ]; then
    ensure_label "solved-verified" "0e8a16" "Closed by issue-solver against evidence"
    act gh issue edit "$n" --repo "$REPO" --add-label solved-verified
    remove_label_if_present "$n" "closure-blocked"
    upsert_comment "$n" "$comment"
    if [ "$state" = "open" ]; then
      act gh issue close "$n" --repo "$REPO" --reason completed
      note "#$n: closed as Done (solved-verified)"
    else
      note "#$n: already closed; verification evidence posted"
    fi
  else
    ensure_label "closure-blocked" "d93f0b" "Issue-solver could not verify all criteria"
    act gh issue edit "$n" --repo "$REPO" --add-label closure-blocked
    upsert_comment "$n" "$comment"
    if [ "$state" != "open" ]; then
      act gh issue reopen "$n" --repo "$REPO"
      note "#$n: REOPENED — criteria no longer hold on $(git rev-parse --short HEAD)"
    else
      note "#$n: left open — closure blocked by failing criteria"
    fi
  fi
}

# label_hygiene: solver-managed labels are solver output. An issue carrying
# one without a live manifest was labeled by hand (or its manifest was a
# documentation example); strip it and say so once.
label_hygiene() {
  local lbl n
  for lbl in solved-verified closure-blocked; do
    while read -r n; do
      [ -n "$n" ] || continue
      if has_live_manifest "$n"; then continue; fi
      note "hygiene: #$n carries '$lbl' but has no live manifest"
      remove_label_if_present "$n" "$lbl"
      if [ "$DRY" -eq 0 ]; then
        local has_note
        has_note="$(gh issue view "$n" --repo "$REPO" --json comments \
          --jq ".comments | map(select(.body | contains(\"$HYGIENE_MARKER\"))) | length" 2>/dev/null || echo 0)"
        if [ "${has_note:-0}" -eq 0 ]; then
          gh issue comment "$n" --repo "$REPO" --body "$HYGIENE_MARKER
'solved-verified' / 'closure-blocked' labels are managed by the issue-solver and require a live acceptance manifest (see docs/solver/README.md). Removed the stale label." >/dev/null 2>&1 || true
        fi
      else
        echo "issue-solver: [dry-run] post hygiene note on #$n"
      fi
    done < <(gh issue list --repo "$REPO" --state all --label "$lbl" --limit 200 --json number --jq '.[].number' 2>/dev/null || true)
  done
}

pr_mode() {
  local pr="${ARG:?usage: issue-solver.sh <pr-number>}"
  gh pr view "$pr" --repo "$REPO" --json state --jq .state | grep -q MERGED \
    || die "PR #$pr is not merged; solving runs on merge"
  local body title sha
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
  if [ -n "$recent" ]; then
    local n closed_at cutoff
    cutoff="$(date -u -d "-${days} days" +%s 2>/dev/null || date -u -v-${days}d +%s 2>/dev/null)"
    for n in $recent; do
      closed_at="$(gh issue view "$n" --repo "$REPO" --json closedAt --jq .closedAt)"
      [ "$(date -u -d "$closed_at" +%s 2>/dev/null)" -ge "$cutoff" ] || continue
      note "guard: re-verifying #$n (closed $closed_at)"
      solve_issue "$n" "reopen guard (scheduled re-verification)"
    done
  else
    note "guard: no solved-verified closures to re-verify"
  fi
  label_hygiene
}

case "$MODE" in
  pr) pr_mode ;;
  guard) guard_mode ;;
esac
note "done (mode=$MODE dry_run=$DRY)"
