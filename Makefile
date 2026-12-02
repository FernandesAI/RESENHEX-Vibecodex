UPSTREAM_URL ?= https://github.com/BaaRai/ARTEX.git

.PHONY: sync-upstream --open-pr drift ci

# Rebase this fork onto upstream main. Idempotent; on conflict it writes
# docs/sync/conflicts-<sha>.md and exits 1 with the rebase left in progress.
# `make sync-upstream --open-pr` additionally pushes and opens a sync PR
# (only when the rebase is clean).
sync-upstream:
	@bash scripts/sync-upstream.sh $(filter-out $@,$(MAKECMDGOALS))

# Accept the flag form `make sync-upstream --open-pr`: make would otherwise
# reject the unknown option, so we register it as a no-op goal and forward it.
--open-pr:
	@:

# Report divergence from upstream (see scripts/drift-allowlist.txt).
drift:
	@bash scripts/check-drift.sh

# Local equivalent of the CI go job (tests need a reachable Postgres; see
# ARTEX_PG_DSN in .env.example).
ci:
	@files=$$(gofmt -l $$(git ls-files '*.go')); \
	if [ -n "$$files" ]; then echo "gofmt required:"; echo "$$files"; exit 1; fi
	go build ./...
	go vet ./...
	go test -p 1 ./...
