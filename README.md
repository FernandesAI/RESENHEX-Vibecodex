<div align="center">

# RESENHEX: Vibecodex

**ARTEX keeps the receipts. Vibecodex keeps improving.**

</div>

RESENHEX: Vibecodex is a fork of [BaaRai/ARTEX](https://github.com/BaaRai/ARTEX)
(English fork of [Autumn-27/ARTEX](https://github.com/Autumn-27/ARTEX)), both
AGPL-3.0. Every ARTEX primitive is preserved unchanged: the dual-graph
architecture, the planner/worker separation, the evidence-bound findings, the
recording MITM proxy, the approval gates, and the single-binary deployment.
Vibecodex adds an autonomy layer — `internal/vibecodex/` — that plugs into the
existing planner/worker loop through four build-tag-gated hooks.

## Attribution

- Upstream: [BaaRai/ARTEX](https://github.com/BaaRai/ARTEX), AGPL-3.0
- Origin: [Autumn-27/ARTEX](https://github.com/Autumn-27/ARTEX), AGPL-3.0

This fork keeps the AGPL-3.0 license and carries both attributions. The
`ARTEX_*` environment variables, the Postgres schema, and the embedded
frontend are inherited unchanged so upstream rebases stay tractable (see
[docs/migration.md](docs/migration.md)).

## What ARTEX gives us (unchanged)

| Upstream ARTEX capability | Vibecodex delta |
|---|---|
| Self-hosted Go binary with embedded Next.js UI (`go:embed`) | Binary renamed `resenhex-vibecodex`; build unchanged |
| PostgreSQL as the only external dependency, idempotent embedded schema | Untouched |
| Shared asset graph (`root_domain / subdomain / ip / service / app / endpoint`) | Untouched |
| Per-task exploration graph (`goal / intent / fact / finding / hint`) + `exploration_anchors` | Extended by the causal memory layer (Phase 3) |
| Planner emits intents; workers claim one, run real tools, write facts/findings, stop | Dispatch decision routes through the intent auction and OPSEC governor behind `-tags vibecodex` |
| Recording MITM proxy (port 8788) + browser extension evidence binding | Untouched; evidence feeds the adversarial twin (Phase 2) |
| Approvals, argv-prefix rules, scope/deny gates, token/turn budgets, target noise governor | Preserved; extended with detection/collateral budgets, reversibility budget, circuit breaker, kill switch |
| Model-agnostic LLM layer (Anthropic / OpenAI-compatible / Ollama, multi-provider rotation) | Untouched |

## The Vibecodex layer

Each capability group is a package under `internal/vibecodex/`. In this
genesis PR every package is a **stub**: documented interfaces plus a
compile-time assertion that the stub satisfies them. The roadmap schedules
the implementations. Architecture and interfaces: [docs/vibecodex.md](docs/vibecodex.md).

- **Reasoning & planning** (`contract`, `auction`) — Goal Contracts freeze a
  natural-language goal into preconditions, postconditions, invariants and
  hard budgets before the planner begins; the planner reads the contract and
  cannot widen it. The intent auction replaces first-claim dispatch with ROI
  awarding, backed by a world-model rollout engine and a probe planner for
  low-confidence states.
- **Verification** (`twin`) — an adversarial twin with no access to the
  producer's reasoning trace falsifies proofs against raw evidence; a
  defender simulator feeds restraint budgets; a cross-family consensus engine
  governs high-stakes decisions; a deterministic proof checker fails closed.
- **Memory & learning** (`memory`) — a causal memory graph beyond ARTEX's
  dual graphs, a skill compiler for successful traces, an anti-pattern miner
  for failed ones, sleep consolidation between goals, and a self-model the
  auction bids from.
- **OPSEC as restraint** (`opsec`) — a forensic footprint tracker with a
  detection budget and a collateral budget from the goal contract; intents
  that would exceed either are rejected, not reshaped. Detectability is used
  to do less, never to hide.
- **Synthesis** (`synthesis`) — genetic tool synthesis when no registered
  tool satisfies an intent, and a zero-day hypothesis engine for
  authorized-scope vulnerability discovery with differential probing.
- **Self-merge pipeline** (`selfmerge`) — a bounded self-modification ladder
  (S0–S5) with a reversibility budget, cryptographic Proof-of-Review,
  shadow-then-promote merging, behavioral-fingerprint signing, a circuit
  breaker, a kill switch, and Constitution-as-Code. The system cannot
  advance its own trust tier.

## Autonomy posture

ARTEX ships autonomy with brakes: approvals, scope gates, budgets. Vibecodex
preserves every one of them and extends the set — detection budget,
collateral budget, reversibility budget, circuit breaker, kill switch,
constitution-as-code. Model or provider refusals are surfaced to the operator
as errors, never silently retried, rerouted, or worked around. The operator
is the governance layer; the goal contract is the limit.

## Quick start

Same as upstream, new binary name, same ports (UI `8787`, MITM proxy `8788`):

```bash
cp .env.example .env   # set POSTGRES_PASSWORD, API keys
docker compose up -d --build
# UI: http://127.0.0.1:8787
```

Local build:

```bash
go build -tags embedui -o resenhex-vibecodex ./cmd/resenhex-vibecodex
```

Builds with or without `-tags vibecodex`; without the tag the binary behaves
exactly like upstream ARTEX.

## Status

**Pre-alpha.** This fork is at the genesis milestone: the autonomy layer is
interface stubs, the engine loop is untouched, and nothing in this PR changes
ARTEX behavior. See [ROADMAP.md](ROADMAP.md) for the phased plan and
[docs/vibecodex.md](docs/vibecodex.md) for the layer's architecture.

## License

AGPL-3.0 — inherited from upstream; see [LICENSE](LICENSE).
