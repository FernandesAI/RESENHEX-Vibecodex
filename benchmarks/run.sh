#!/usr/bin/env bash
# Benchmark harness runner (PR-003). Wraps `go test -tags bench ./benchmarks/...`
# with reproducibility and failure-path checks. See docs/bench.md.
#
# Usage:
#   bash benchmarks/run.sh                     # one green run
#   bash benchmarks/run.sh --twice-identical   # two runs must agree exactly
#   bash benchmarks/run.sh --seed-failure      # seeded failure must exit non-zero
#   bash benchmarks/run.sh --update-baseline   # rewrite baseline.json from a green run
#   TAGS=vibecodex bash benchmarks/run.sh      # extra build tags (bench is always on)
#
# Exit codes: 0 green; 1 reproducibility/failure-path/baseline violation.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

go_test() {
  go test -tags "bench ${TAGS:-}" -count=1 ./benchmarks/...
}

extract_lines() {
  python3 - "$1" <<'PY'
import json, sys
with open(sys.argv[1]) as f:
    for r in json.load(f):
        print(f"{r['id']}:{r['status']}")
PY
}

mode="${1:-run}"

case "$mode" in
  run)
    go_test
    echo "bench: corpus green"
    ;;
  --twice-identical)
    out1="$(mktemp)"; out2="$(mktemp)"
    trap 'rm -f "$out1" "$out2"' EXIT
    BENCH_OUT="$out1" go_test >/dev/null
    BENCH_OUT="$out2" go_test >/dev/null
    if ! diff -u <(extract_lines "$out1") <(extract_lines "$out2"); then
      echo "bench: two runs differ (not reproducible)" >&2
      exit 1
    fi
    echo "bench: two runs identical ($(extract_lines "$out1" | wc -l | tr -d ' ') primitives)"
    ;;
  --seed-failure)
    if BENCH_SEED_FAILURE=http_get_ok go_test >/dev/null 2>&1; then
      echo "bench: seeded failure did NOT fail the run" >&2
      exit 1
    fi
    echo "bench: seeded failure correctly failed the run"
    ;;
  --update-baseline)
    out="$(mktemp)"
    trap 'rm -f "$out"' EXIT
    BENCH_OUT="$out" go_test >/dev/null
    python3 - "$out" benchmarks/baseline.json <<'PY'
import json, sys
with open(sys.argv[1]) as f:
    results = json.load(f)
failed = [r["id"] for r in results if r["status"] != "pass"]
if failed:
    sys.exit(f"refusing to update baseline: failing primitives: {', '.join(failed)}")
with open(sys.argv[2], "w") as f:
    json.dump({"expected_pass": sorted(r["id"] for r in results)}, f, indent=2)
    f.write("\n")
print("bench: baseline.json updated")
PY
    ;;
  *)
    echo "usage: $0 [--twice-identical|--seed-failure|--update-baseline]" >&2
    exit 1
    ;;
esac
