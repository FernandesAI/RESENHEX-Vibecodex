# Upstream rename ledger (docs/migration.md)

This fork renames the Go module, the primary binary, and the primary local
image, and adds `internal/vibecodex/`. Everything else is inherited. This
file lists every rename so upstream rebases stay tractable; PR-002 automates
rebase conflict reporting against this list.

## Renames applied in PR-001

| Upstream | Fork | Files touched |
|---|---|---|
| `module github.com/Autumn-27/artex` | `module github.com/FernandesAI/RESENHEX-Vibecodex` | `go.mod` |
| `github.com/Autumn-27/artex/...` imports | `github.com/FernandesAI/RESENHEX-Vibecodex/...` | 425 `.go` files (mechanical sed on import paths only) |
| `cmd/artex/` | `cmd/resenhex-vibecodex/` | directory rename (`git mv`) |
| binary name `artex` | `resenhex-vibecodex` | `build.sh` (`binary_name`, `package_name`, dist dirs), `install.sh`, `update.sh` |
| `/out/artex`, `/app/artex` | `/out/resenhex-vibecodex`, `/app/resenhex-vibecodex` | `Dockerfile`, `egress-guard/export-scope.sh`, `docs/OPS.md` |
| `image: artex:local` | `image: resenhex-vibecodex:local` | `docker-compose.yml` |
| `./cmd/artex` in test/build invocations | `./cmd/resenhex-vibecodex` | `.github/workflows/ci.yml`, `scripts/verify.sh`, `scripts/rotate-secrets.sh`, `dev.sh`, `server/*.go` comments |
| `README.md` | new fork README | `README.md` |
| — | new files | `ROADMAP.md`, `docs/vibecodex.md`, `docs/migration.md`, `internal/vibecodex/**` |

## Deliberately NOT renamed (internal identifiers)

Renaming these would break the embedded Next.js routes, the Postgres schema,
operator configs, or cross-file compose overrides — so they stay `artex`:

- **`ARTEX_*` environment variables** (`ARTEX_PG_DSN`, `ARTEX_LLM_PROVIDER`,
  `ARTEX_VERSION`, `ARTEX_RUNNER_TOKEN`, …) — used by `docker-compose*.yml`,
  CI, `install.sh`, `update.sh`, and the frontend.
- **Postgres identifiers** — `POSTGRES_USER: artex`, db `artex`, test
  databases `artextest*` in CI.
- **Compose service names** (`artex`, `artex-runner`, `artex-worker`,
  `artex-egress-proxy`) — the variant compose files
  (`docker-compose.{desktop,egress,ghcr,ghidra,sandbox,selinux}.yml`)
  override these service names; renaming would break `-f` composition.
- **Helper binaries and cmd dirs** — `cmd/artex-runner`,
  `cmd/artex-exec-wrap`, `cmd/artex-egress-proxy`, and the `artex-exec`
  container user.
- **Frontend internals** — `web/` package name, i18n strings, logo asset.
- **Embedded schema and config keys** — anything under `db/` and `config/`.

## Rebase guidance

1. After fetching upstream, expect conflicts in import-path lines across Go
   files. Mechanical fix:
   `git grep -l 'github.com/Autumn-27/artex' -- '*.go' | xargs sed -i 's|github.com/Autumn-27/artex|github.com/FernandesAI/RESENHEX-Vibecodex|g'`
2. Conflicts in `build.sh`, `install.sh`, `update.sh`, `Dockerfile`,
   `docker-compose.yml`, `.github/workflows/ci.yml` around the binary name
   should resolve toward the fork's `resenhex-vibecodex` naming while
   keeping any new upstream logic.
3. New upstream files under `cmd/artex/` land in the old directory; move
   them to `cmd/resenhex-vibecodex/`.
4. `internal/vibecodex/` never conflicts; it is fork-only.
5. If upstream renames anything in the "deliberately NOT renamed" list,
   update this file and the rename in the same PR.
