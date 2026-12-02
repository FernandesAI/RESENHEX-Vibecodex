# The Vibecodex layer

Vibecodex adds an autonomy layer on top of ARTEX without touching the ARTEX
engine loop. Everything new lives in `internal/vibecodex/`, reaches the
engine only through four build-tag-gated hooks, and is scheduled in
[ROADMAP.md](../ROADMAP.md). This PR ships the layer as **stubs**: documented
interfaces, safe-by-default stubs, and compile-time assertions.

## Relationship to ARTEX

ARTEX already provides the foundation this layer builds on:

- the **dual graphs** — a shared asset graph
  (`root_domain / subdomain / ip / service / app / endpoint`) and a per-task
  exploration graph (`goal / intent / fact / finding / hint`) linked by
  `exploration_anchors`;
- **planner/worker separation** — the planner emits intents; workers claim
  one, run real tools, write facts and evidence-bound findings back, stop;
- the **recording MITM proxy** (port 8788) and browser extension that bind
  request/response evidence to findings;
- **autonomy with brakes** — approvals, argv-prefix rules, scope/deny gates,
  token/turn budgets, target noise governor, prompt-injection framing;
- a **model-agnostic LLM layer** with multi-provider rotation.

Vibecodex does not modify any of these. It observes the same objects
(intents, contracts, findings, episodes) and adds decision gates around
them.

## Package map

| Package | Capability | Implements |
|---|---|---|
| `internal/vibecodex/contract` | Goal Contracts: frozen preconditions/postconditions/invariants, budgets, autonomy tier, execution window | PR-004, PR-005 |
| `internal/vibecodex/auction` | Intent Auction, World-Model Rollout, Probe Planner | PR-006, PR-007, PR-008 |
| `internal/vibecodex/twin` | Adversarial Twin, defender simulator, Consensus Engine, deterministic proof checker | PR-009–PR-012 |
| `internal/vibecodex/memory` | Causal Memory Graph, Skill Compiler, Anti-Pattern Miner, Sleep Consolidation, Self-Model | PR-013–PR-019 |
| `internal/vibecodex/opsec` | OPSEC Governor: footprint tracking, detection/collateral budgets, Blast Radius Minimizer | PR-020 |
| `internal/vibecodex/synthesis` | Genetic Tool Synthesis, Zero-Day Hypothesis Engine (authorized scope only) | PR-021, PR-022 |
| `internal/vibecodex/selfmerge` | Trust ladder S0–S5, Reversibility Budget, PoR, Shadow-Then-Promote, behavioral-fingerprint signing, circuit breaker, kill switch, Constitution-as-Code | PR-037–PR-053 |
| `internal/vibecodex/hooks` | The four engine integration points, gated by the `vibecodex` build tag | wiring in PR-007+ |

Each capability package contains `doc.go` (package contract), `types.go`
(the interfaces the engine will call), `stub.go` (a safe-by-default stub
with `var _ Interface = (*Stub)(nil)` assertions), and `TODO.md` (the PRs
that implement it).

## The four hooks

`internal/vibecodex/hooks` defines the only contact surface with the
engine:

```go
BeforeDispatch(intent, contract, footprint) (DispatchDecision, error)
AfterVerify(finding, proof) (VerifyVerdict, error)
AfterGoal(episode) error
OnEvolutionProposal(proposal) error
```

- **BeforeDispatch** runs the intent auction and the OPSEC governor before a
  worker claims an intent. It can only reject: the planner still decides
  what exists, the auction decides what runs now.
- **AfterVerify** runs the adversarial twin (and, for high-stakes findings,
  the consensus engine) after a worker reports a finding with bound
  evidence. Unverified findings do not become results.
- **AfterGoal** triggers sleep consolidation when a goal task finishes.
- **OnEvolutionProposal** is the single entry into the self-merge pipeline
  when the system proposes changing itself.

### Build-tag gating

Without `-tags vibecodex`, `hooks.Active()` returns `nil` and the binary
behaves exactly like upstream ARTEX. With the tag, `Active()` returns a
registry wired to the layer's implementations. Until the implementing PRs
land, the wired stubs **fail closed**: dispatch is blocked, findings are
rejected, the kill switch reports engaged, the budget reports frozen, the
circuit breaker reports tripped, and evolution proposals are refused.

## Data flow (target state)

```
NL goal
  └─ contract.Compiler ──► frozen Goal Contract (budgets, tier, window)
        │
        ▼
   ARTEX planner (unchanged) ──► intents
        │
        ▼
   hooks.BeforeDispatch
        ├─ auction: bidders bid (value, cost, confidence, risks)
        ├─ world model: rollout of candidate sequences; low confidence ⇒ probe
        ├─ opsec.Governor: detection + collateral budget check (reject-only)
        └─ award by ROI, or block
        │
        ▼
   ARTEX workers (unchanged) ──► facts, findings + evidence
        │
        ▼
   hooks.AfterVerify
        ├─ twin.Falsifier: contract + proof + raw evidence (no reasoning trace)
        ├─ twin.DefenderSim: detection estimate → feeds budgets
        ├─ twin.ProofChecker: deterministic, fails closed
        └─ twin.ConsensusEngine: cross-family quorum for high stakes
        │
        ▼
   verified findings (ARTEX evidence-bound, unchanged)
        │
        ▼ (goal ends)
   hooks.AfterGoal ──► memory.Consolidator: replay, distill, prune, reconcile
        │
        ▼ (system proposes changing itself)
   hooks.OnEvolutionProposal ──► selfmerge pipeline:
        constitution check → reversibility budget spend → shadow branch →
        regression suite → promotion → PoR → canary → auto-revert on regression
        (circuit breaker + kill switch guard the whole path)
```

## Trust ladder

| Tier | Name | What the system may do |
|---|---|---|
| S0 | Observe | Watch only |
| S1 | Propose | Open PRs for human review |
| S2 | Self-Review | Twin comments on and can block its own PRs |
| S3 | Self-Iterate | Address review comments within budget (human approves merges) |
| S4 | Auto-Merge (bounded) | Auto-merge non-capability PRs after shadow + canary |
| S5 | Full Autonomy | Quorum-gated merging of all PRs |

Promotion and demotion are measured from the append-only event log and
require operator approval plus statistical significance; **the system cannot
advance its own tier**. Demotion is automatic. The kill switch
(`resenhex-vibecodex merge halt`) is immediate, logged, and cannot be
disabled by the system.

## Autonomy posture

Operational brakes are preserved from ARTEX and extended: detection budget,
collateral budget, reversibility budget, circuit breaker, kill switch,
constitution-as-code. There is no evasion layer and no refusal-bypass
routing: model and provider refusals surface to the operator as errors.
The operator is the governance layer; the goal contract is the limit.

## Descoped

Counter-forensic tooling (log tampering, artifact TTL/removal, timing
obfuscation, behavioral cloaking, detection-window exploitation), payload
and C2 development, and refusal-routing are deliberately excluded. See the
"Descoped capabilities" section of [ROADMAP.md](../ROADMAP.md).
