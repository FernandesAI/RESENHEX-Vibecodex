UPSTREAM_URL ?= https://github.com/BaaRai/ARTEX.git

.PHONY: sync-upstream sync-upstream-open-pr drift ci bench

# Rebase this fork onto upstream main. Idempotent; on conflict it writes
# docs/sync/conflicts-<sha>.md and exits 1 with the rebase left in progress.
#
# Opening a sync PR (only when the rebase is clean):
#   make sync-upstream-open-pr
#   make sync-upstream OPEN_PR=1
# (a literal `make sync-upstream --open-pr` is swallowed by GNU make's own
# option parser, so the flag is exposed as a target/variable instead).
sync-upstream:
	@bash scripts/sync-upstream.sh $(if $(OPEN_PR),--open-pr,)

sync-upstream-open-pr:
	@bash scripts/sync-upstream.sh --open-pr

# Report divergence from upstream (see scripts/drift-allowlist.txt).
drift:
	@bash scripts/check-drift.sh

# Benchmark harness (PR-003). Stdlib-only corpus; no Postgres needed.
# Extra tags: make bench TAGS=vibecodex
bench:
	@go test -tags "bench $(TAGS)" -count=1 ./benchmarks/...

# Local equivalent of the CI go job (tests need a reachable Postgres; see
# ARTEX_PG_DSN in .env.example).
ci:
	@files=$$(gofmt -l $$(git ls-files '*.go')); \
	if [ -n "$$files" ]; then echo "gofmt required:"; echo "$$files"; exit 1; fi
	go build ./...
	go vet ./...
	go test -p 1 ./...
