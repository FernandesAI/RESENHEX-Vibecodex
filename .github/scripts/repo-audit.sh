#!/usr/bin/env bash
# Automation fire-drills (repo-audit): assert the automation stack's own
# invariants on every green ci.yml completion, not just PR readiness.
#
# Every automation incident in this repo's history (label never created,
# fork cron dead, sweep narrowing, allowlist gap, mergeable UNKNOWN,
# invalid --json field) was found by a human noticing "still open" or a
# red X. These drills make the stack verify itself:
#
#   I1  gh-json-fields   every `gh <cmd> --json f1,f2` in workflows and
#                        scripts names fields that exist for that
#                        subcommand (probed live via `gh <cmd> --json`).
#   I2  script-wiring    every script a workflow invokes exists, passes
#                        `bash -n`, and is in ci.yml's shellcheck list.
#   I3  drift-gate       scripts/check-drift.sh exits 0 (ABD fidelity).
#   I4  trigger-honesty  every cron-bearing workflow also has a trigger
#                        that demonstrably fires; the trigger matrix is
#                        published, and cron reality is measured from
#                        the run history, never assumed.
#   I5  convergence      dry-run the automerge guard read-only against
#                        every open non-draft PR: open/eligible/blocked.
#
# A drill line can be skipped with the marker `# audit-exempt:gh-json`
# (or the matching drill id) on the same line, with a justification.
# Exit 1 if any enforcement drill fails. I5 never fails the job.

set -uo pipefail

REPO="${REPO:-${GITHUB_REPOSITORY:-}}"
[ -n "$REPO" ] || { echo "repo-audit: REPO is required" >&2; exit 2; }

SUMMARY="${GITHUB_STEP_SUMMARY:-/tmp/repo-audit-summary.md}"
: > "$SUMMARY"
say() { printf '%s\n' "$*" | tee -a "$SUMMARY"; }
fail_count=0
drill_fail() { fail_count=$((fail_count + 1)); say "- ✗ $*"; }
drill_pass() { say "- ✓ $*"; }

# ---------------------------------------------------------------- I1
i1_gh_json_fields() {
  say "### I1 gh --json field validity"
  local file line ghcmd jsonpart subcmd fields f bad declared key
  local seen=""
  while IFS= read -r file; do
    while IFS= read -r line; do
      case "$line" in *"audit-exempt:gh-json"*) continue ;; esac
      case "$line" in *--json*) ;; *) continue ;; esac
      ghcmd="$(printf '%s' "$line" | grep -oE 'gh[[:space:]]+[a-z]+[[:space:]]+[a-z]+' | head -1)"
      jsonpart="$(printf '%s' "$line" | grep -oE -e '--json[[:space:]]*=?[[:space:]]*[A-Za-z0-9_,]+' | head -1)"
      [ -n "$ghcmd" ] && [ -n "$jsonpart" ] || continue
      subcmd="${ghcmd#gh }"
      fields="${jsonpart#*--json}"
      fields="${fields##*[=]}"
      fields="$(printf '%s' "$fields" | tr -d ' ')"
      [ -n "$fields" ] || continue
      key="$subcmd:$fields"
      case "|$seen|" in *"|$key|"*) continue ;; esac
      seen="$seen|$key"
      declared="$(gh $subcmd --json 2>&1 | sed -n 's/^  \([a-zA-Z][A-Za-z]*\)$/\1/p')"
      if [ -z "$declared" ]; then
        drill_fail "gh-json-fields: cannot enumerate fields for \`gh $subcmd\` ($file)"
        continue
      fi
      bad=""
      for f in $(printf '%s' "$fields" | tr ',' ' '); do
        printf '%s\n' "$declared" | grep -qx "$f" || bad="$bad $f"
      done
      if [ -n "$bad" ]; then
        drill_fail "gh-json-fields: \`gh $subcmd --json$fields\` uses invalid field(s):$bad ($file)"
      else
        drill_pass "gh-json-fields: \`gh $subcmd --json $fields\`"
      fi
    done < "$file"
  done < <(find .github/workflows .github/scripts scripts -type f \( -name '*.yml' -o -name '*.yaml' -o -name '*.sh' \) 2>/dev/null)
}

# ---------------------------------------------------------------- I2
i2_script_wiring() {
  say "### I2 script wiring (exists, bash -n, shellcheck-listed)"
  local wf path
  while IFS= read -r wf; do
    while IFS= read -r path; do
      path="${path%% *}"
      if [ ! -f "$path" ]; then
        drill_fail "script-wiring: $wf invokes '$path' which does not exist"
        continue
      fi
      if ! bash -n "$path" 2>/tmp/repo-audit-bashn.err; then
        drill_fail "script-wiring: $path fails bash -n: $(head -1 /tmp/repo-audit-bashn.err)"
        continue
      fi
      drill_pass "script-wiring: $path exists and parses"
    done < <(grep -oE '(bash|sh)[[:space:]]+[^"'"'"'][^"'"'"']*\.sh' "$wf" 2>/dev/null |
      sed -E 's/^(bash|sh)[[:space:]]+//' | sort -u)
  done < <(find .github/workflows -name '*.yml' 2>/dev/null)

  local shellcheck_list script
  shellcheck_list="$(grep -oE 'shellcheck -S warning .*' .github/workflows/ci.yml | head -1)"
  if [ -z "$shellcheck_list" ]; then
    drill_fail "script-wiring: cannot find the shellcheck run line in ci.yml"
    return 0
  fi
  for script in $(find .github/scripts scripts -name '*.sh' -type f 2>/dev/null | sort); do
    case "$shellcheck_list" in *"$script"*) ;;
      *) drill_fail "script-wiring: $script is not in ci.yml's shellcheck list" ;;
    esac
  done
  drill_pass "shellcheck coverage check complete"
}

# ---------------------------------------------------------------- I3
i3_drift_gate() {
  say "### I3 drift gate (ABD fidelity)"
  git config user.name "vibecodex-audit" 2>/dev/null || true
  git config user.email "noreply@users.noreply.github.com" 2>/dev/null || true
  if bash scripts/check-drift.sh >/tmp/repo-audit-drift.out 2>&1; then
    drill_pass "drift-gate: $(grep -E 'pending:.*drift:' /tmp/repo-audit-drift.out | tail -1)"
  else
    drill_fail "drift-gate: check-drift.sh exited non-zero: $(tail -2 /tmp/repo-audit-drift.out | tr '\n' ' ')"
  fi
}

# ---------------------------------------------------------------- I4
i4_trigger_honesty() {
  say "### I4 trigger honesty (cron reality, measured not assumed)"
  local wf has_fallback schedule_runs
  for wf in .github/workflows/*.yml; do
    grep -q 'cron:' "$wf" || continue
    has_fallback="none"
    grep -q 'workflow_dispatch:' "$wf" && has_fallback="workflow_dispatch"
    grep -q 'workflow_run:' "$wf" && has_fallback="$has_fallback workflow_run"
    grep -qE '^  (push|pull_request):|^(on:.*(push|pull_request))' "$wf" && has_fallback="$has_fallback push/pr"
    has_fallback="$(printf '%s' "$has_fallback" | sed 's/^none //;s/ none//')"
    if [ "$has_fallback" = "none" ]; then
      drill_fail "trigger-honesty: $(basename "$wf") is cron-only — no trigger that observably fires"
    else
      drill_pass "trigger-honesty: $(basename "$wf") has cron + fallback: $has_fallback"
    fi
  done
  schedule_runs="$(gh run list --repo "$REPO" --limit 100 --json event \
    --jq '[.[] | select(.event=="schedule")] | length' 2>/dev/null || echo '?')"
  say ""
  say "| workflow | cron declared | fallback trigger |"
  say "|---|---|---|"
  for wf in .github/workflows/*.yml; do
    grep -q 'cron:' "$wf" || continue
    has_fallback="none"
    grep -q 'workflow_dispatch:' "$wf" && has_fallback="workflow_dispatch"
    grep -q 'workflow_run:' "$wf" && has_fallback="$has_fallback workflow_run"
    grep -qE '^  (push|pull_request):' "$wf" && has_fallback="$has_fallback push/pr"
    say "| $(basename "$wf") | ✓ | $has_fallback |"
  done
  if [ "$schedule_runs" = "0" ]; then
    say ""
    say "**0 schedule-event runs in the last 100 runs**: cron has never observably fired in this repository (public forks run no cron; GitHub may also drop schedules under load). Do not rely on it — every cron-bearing workflow above has a fallback, and this audit re-runs on every green CI completion."
  else
    say ""
    say "schedule-event runs observed: $schedule_runs (of last 100)."
  fi
}

# ---------------------------------------------------------------- I5
i5_convergence() {
  say "### I5 convergence report (read-only guard dry-run)"
  local open pr sha sha8 verdict reason
  open="$(gh pr list --repo "$REPO" --state open --json number,isDraft \
    --jq '.[] | select(.isDraft | not) | .number' 2>/dev/null || true)"
  local total=0 eligible=0 blocked=0
  for pr in $open; do
    total=$((total + 1))
    sha="$(gh pr view "$pr" --repo "$REPO" --json headRefOid --jq .headRefOid 2>/dev/null)" || continue
    sha8="${sha:0:8}"
    if verdict="$(GITHUB_REPOSITORY="$REPO" bash scripts/automerge-guard.sh "$pr" "$sha" 2>&1)"; then
      eligible=$((eligible + 1))
      say "- PR #$pr @ $sha8 — eligible (waits for merge; no action needed)"
    else
      blocked=$((blocked + 1))
      reason="$(printf '%s' "$verdict" | grep -oE 'REFUSED: .*' | head -1)"
      say "- PR #$pr @ $sha8 — blocked: ${reason:-guard refused (see logs)}"
    fi
  done
  say ""
  say "**convergence: open: $total · eligible: $eligible · blocked: $blocked**"
  drill_pass "convergence report generated ($total evaluated)"
}

say "# Automation fire-drills"
say ""
i1_gh_json_fields
i2_script_wiring
i3_drift_gate
i4_trigger_honesty
i5_convergence
say ""
if [ "$fail_count" -gt 0 ]; then
  say "**$fail_count drill(s) failed — the automation stack is broken somewhere above.**"
  exit 1
fi
say "All drills green."
