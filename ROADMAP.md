# ROADMAP — RESENHEX: Vibecodex

> **Convention:** every PR is independently reviewable, lands with tests, and
> (from Phase 8 onward) is itself merged by the system once the self-merge
> pipeline is ready. A phase does not close until its exit criteria pass on a
> reproducible benchmark harness. Estimates are engineer-weeks for one
> full-time contributor. Upstream ARTEX PRs are not re-litigated; this
> roadmap starts after the fork.

## Descoped capabilities (deliberately not on this roadmap)

The following were removed from the original proposal and are out of scope
for this fork. PRs will not implement them and the `internal/vibecodex/`
interfaces deliberately exclude them:

- **Counter-forensics and evasion** — log-integrity tampering, artifact
  TTL/removal, timing obfuscation, a behavioral cloak scored on
  indistinguishability from human activity, and detection-window
  exploitation (scheduling operations inside defender detection lead time).
  The OPSEC governor keeps the detection and collateral **budgets** as
  restraint: detectability is used to do less, never to hide.
- **Payload and C2 development** — polymorphic self-modifying payloads and
  C2 transport weaving with cross-protocol failover.
- **Refusal bypass** — the economic router routes on cost, quality and
  reliability only. Model or provider refusals are surfaced to the operator
  as errors, never silently retried, rerouted, or treated as failures to
  route around.

## Phase 0 — Fork substrate (weeks 1–2)

**PR-001 (this PR)** — Fork genesis, rename, stubs, hooks, docs.
*Acceptance:* `go build`/`go test` green with and without `-tags vibecodex`;
every stub satisfies its interface; hooks compile only under the tag;
README/ROADMAP/docs present.

**PR-002** — Upstream sync automation. A `Makefile` target and CI job that
rebases the fork's `main` onto `BaaRai/ARTEX:main` and surfaces conflicts in
`docs/migration.md`. *Acceptance:* a simulated upstream commit rebases
cleanly or reports a precise conflict list. **Delivered** (three-way merge
sync, drift enforcement, sync PR automation).

**PR-003** — Benchmark harness. A reproducible corpus of goals
(HTTP-heavy, service-enumeration, cloud-IAM, identity) with per-primitive
pass/fail. *Acceptance:* the harness runs green on upstream ARTEX; the
fork's stubs do not regress it. **Delivered** (`benchmarks/` — stdlib-only
corpus, see `docs/bench.md`).

## Phase 1 — Contracts and auction (weeks 3–10)

**PR-004** — Goal Contract schema and parser. JSON Schema for
preconditions, postconditions, invariants, budgets (tokens, wall-clock,
compute, detection, collateral), autonomy tier, execution window.
Deterministic validation: every clause cites a source span or is
`assumed: true`. *Acceptance:* invalid contracts rejected with line-level
errors; round-trip preserved.

**PR-005** — Contract Compiler (LLM-assisted, deterministic validation).
NL goal → candidate contract, with the ARTEX planner unchanged downstream.
The contract is frozen before the planner emits its first intent.
*Acceptance:* on 50 goals, ≥90% of postconditions correct by two human
reviewers; no silent assumptions.

**PR-006** — World-Model Rollout engine. `predict(state, action) →
distribution over next states + cost`. Backends: tabular (deterministic
tool domains), LLM-simulated, hybrid. *Acceptance:* 32-sequence rollout
<2s p95 (tabular); calibration error <15%.

**PR-007** — Intent Auction. Bidders submit `(value, cost, confidence,
detection_risk, collateral_cost)`; award by ROI subject to contract
budgets. Replaces first-claim dispatch behind `-tags vibecodex`.
*Acceptance:* auction beats first-claim by ≥10% on value/cost over 100
intents; no contract-budget violation.

**PR-008** — Probe Planner. When rollout confidence is below threshold,
design a reversible action that maximizes information gain per cost.
*Acceptance:* probes reduce rollout variance ≥30% at ≤10% of full-action
cost.

## Phase 2 — Verification (weeks 11–18)

**PR-009** — Adversarial Twin. Separate process, separate context, distinct
model instance. Input: contract, proof artifact, raw evidence — no producer
reasoning trace. *Acceptance:* catches ≥80% of injected false proofs; zero
false "falsified" on valid proofs.

**PR-010** — Twin defender persona. EDR/SIEM/SOC simulator inside the twin;
rewarded for detecting the producer's operation. Its detection estimates
feed the OPSEC governor's restraint budgets. *Acceptance:* twin detection
rate improves on the benchmark corpus over 10 consolidation cycles.

**PR-011** — Consensus Engine. Cross-family quorum for high-stakes
decisions; disagreement escalates to a judge model from a fourth family.
*Acceptance:* ≥90% of valid capability decisions approved, 100% of seeded
invalid ones rejected, on a 50-case set.

**PR-012** — Deterministic proof checker. Per-domain proof objects; forged
and tampered proofs fail closed; same trace + contract → same verdict.
*Acceptance:* seeded forgeries and trace tampering both rejected; verifier
replay is bit-for-bit deterministic.

## Phase 3 — Memory and learning (weeks 19–28)

**PR-013** — Causal Memory Graph. Schema beyond ARTEX's dual graphs:
`causes / do(X) / contradicts / confirms / propagates_in`. Postgres with
adjacency indexes and a small query DSL. *Acceptance:* 1M nodes / 5M edges;
3-hop causal query <50ms p95.

**PR-014** — Episodic trace store and retrieval. Indexed by contract
embedding, tool sequence, outcome, causal signature, detection signature.
*Acceptance:* top-5 retrieval beats keyword baseline by ≥25% nDCG on a
200-episode corpus.

**PR-015** — Skill Compiler. Trace → typed parametric skill → generated
tests → versioned registration. *Acceptance:* 10 traces compile to skills
that pass generated tests on 3 unseen parameterizations each.

**PR-016** — Anti-Pattern Miner. Failed traces → negative skills that lower
(not block) matched-intent expected value. *Acceptance:* known failure mode
flagged before the first tool call in ≥70% of replays.

**PR-017** — Self-Model. Explicit per-task / per-tool / per-skill / per-TTP
competence, calibration, and detection probability, wired into the auction.
*Acceptance:* self-model calibration error <10% over 200 episodes.

**PR-018** — Sleep Consolidation. Replay, distill, prune, reconcile, dream.
Contradiction policy: evidence → recency → probe. *Acceptance:* memory drops
≥15% with no regression-suite loss; contradictions surfaced, not silently
resolved.

**PR-019** — Library Drift sentinel. Monitors skill success rate;
quarantines below threshold; files a review report. *Acceptance:* degraded
skill quarantined within 5 invocations.

## Phase 4 — OPSEC as restraint (weeks 29–31)

**PR-020** — OPSEC Governor. Real-time forensic footprint accounting wired
into the auction; detection budget and collateral budget enforced as hard
limits from the goal contract; Blast Radius Minimizer proposes
lower-collateral plan variants (narrower scope, read-only substitutes,
staged confirmation). *Acceptance:* a goal cannot exceed its detection or
collateral budget; minimizer reduces collateral ≥25% vs. baseline on the
corpus.

Descoped: log tampering, artifact TTL/removal, timing obfuscation,
behavioral cloaking, detection-window exploitation.

## Phase 5 — Synthesis (weeks 32–38)

**PR-021** — Genetic Tool Synthesis. Seed population from the intent spec,
AST crossover/mutation, fitness over contract satisfaction, reliability and
cost, sandbox validation, skill compilation of the winner. *Acceptance:* on
20 intents with no registered matching tool, the synthesizer produces a
working tool in ≥70% of cases, passing the same proof checker as a
hand-authored tool.

**PR-022** — Zero-Day Hypothesis Engine. Hypothesis generation from
observed attack surfaces; differential probing; chain synthesis by the
auction. Operates only inside the authorized scope of the goal contract;
confirmed hypotheses are reported through the normal finding path.
*Acceptance:* on a corpus with seeded known-but-unregistered
vulnerabilities, the engine identifies and proves ≥60% without a signature.

Descoped: polymorphic self-modifying payloads and C2 transport weaving.

## Phase 6 — Federation and economics (weeks 39–48)

**PR-023** — Economic governor. Budget as a currency; per-intent and
per-agent ROI accounting. *Acceptance:* a goal cannot overspend; ROI
reported with <2% accounting error.

**PR-024** — Economic router. Route across model profiles by task, cost,
latency, historical success; failover across providers on infrastructure
errors. Refusals are surfaced to the operator as errors, not routed around.
*Acceptance:* achieves ≥90% of best-single-model quality at ≤70% cost on a
mixed workload.

**PR-025** — Federation protocol v0. Node identity, signed skill manifests,
opt-in sharing, differential privacy on shared statistics. *Acceptance:*
two nodes share a skill, verify its signature, and never exchange raw
traces.

**PR-026** — Distributed goal scheduling. A goal spans nodes; capability
tokens are node-scoped and cross-node replay-proof. *Acceptance:* two-node
goal completes with a single proof object; cross-node capability replay
fails closed.

**PR-027** — Time-travel debugging. Branch the event stream at any event,
run a counterfactual continuation, diff. *Acceptance:* 100k-event branch +
replay <30s; diff report produced.

## Phase 7 — Self-PR (weeks 49–56)

**PR-028** — Git provider abstraction. GitHub / GitLab / Gitea behind one
interface: branches, PRs, comments, checks. *Acceptance:* contract test
suite passes on all three.

**PR-029** — Branch management and commit signing. Content-addressed
branches; signed commits with a kernel-managed key; deterministic commit
messages from the event log. *Acceptance:* every commit signed and
verifiable; branch names deterministic from the proposal ID.

**PR-030** — PR creation from evolution proposals. Evolution proposals
become PRs at S1. Each PR carries rationale, expected effect, shadow
results, rollback plan. *Acceptance:* a proposal in the evolution engine
becomes a well-formed PR on the target repo.

**PR-031** — PR description generator. PR bodies reconstructed from the
event log: what changed, why, which episodes motivated it, which skills it
affects, which proofs it validated against. *Acceptance:* a reviewer can
reconstruct the change from the description alone; no missing context in
20/20 sampled PRs.

**PR-032** — Self-review bot. The Adversarial Twin in reviewer mode:
inline comments, blocking concerns, suggestions. *Acceptance:* catches ≥70%
of seeded defects in a 50-PR set; zero false blocks on clean PRs.

**PR-033** — Inline comment and suggestion engine. Structured review
output; suggestions are valid patches. *Acceptance:* suggestions apply
cleanly in ≥95% of cases.

**PR-034** — PR iteration loop. On review comments, the producer addresses
them, pushes updates, re-triggers review; capped by budget. *Acceptance:* a
PR with 5 seeded issues converges in ≤3 iterations in ≥80% of trials.

**PR-035** — PR provenance ledger. Every line of every autonomous PR
traces to an episode, skill, or evolution decision. *Acceptance:* for any
line, the ledger returns the originating episode ID.

**PR-036** — Null PR Genesis. The first autonomous PR is a null change that
exercises the full pipeline end-to-end. *Acceptance:* null PR completes
creation → review → shadow → canary → promotion → PoR → revert-automation
dry-run.

## Phase 8 — Self-merge, bounded (weeks 57–68)

**PR-037** — Shadow branch deployment. Merges land on
`resenhex-vibecodex/shadow` and run the full regression suite before
promotion. *Acceptance:* a merge that fails shadow never reaches `main`;
shadow state is isolated and reproducible.

**PR-038** — Canary measurement harness. Post-promotion canary window
measures error rate, latency, capability regressions against baseline.
*Acceptance:* canary detects a seeded regression within 15 minutes;
baseline comparison statistically sound.

**PR-039** — Regression bisection engine. On canary regression, bisect the
diff to the minimal culprit and revert only that. *Acceptance:* seeded
multi-line regressions bisected to ≤3 lines in ≥90% of trials.

**PR-040** — Reversibility Budget. Trust capital: refills on success,
drains on revert, freezes at zero. *Acceptance:* budget refills/drains
correctly in simulation; freeze triggers at zero; operator can top up.

**PR-041** — Proof-of-Review (PoR). Review transcript, shadow results,
consensus votes, budget state, merkle root, signatures. *Acceptance:* PoR
verifies offline; tampering any field breaks verification; PoR published in
release notes.

**PR-042** — Behavioral-fingerprint signing. Autonomous PR signatures
derive from the agent's recent behavioral state; anomalous state
invalidates. *Acceptance:* a simulated drift event (e.g. 3 reverts in 1
hour) invalidates signing until re-attestation.

**PR-043** — Merge protocol S3. Human approves; system executes the merge,
emits PoR, updates the ledger. *Acceptance:* S3 merges are reproducible and
auditable; every merge has a PoR.

**PR-044** — Merge protocol S4. Non-capability PRs auto-merge after shadow
+ canary pass; capability PRs route to a human inbox. *Acceptance:*
non-capability PRs merge autonomously in ≥95% of trials with no regression;
capability PRs routed correctly.

**PR-045** — Self-merge circuit breaker. N reverts in M hours disables
autonomous merging; reset requires a signed operator action.
*Acceptance:* triggers correctly; reset requires operator signature; state
survives restart.

**PR-046** — Automatic revert on regression. Canary regression triggers
bisection + revert + issue creation with the PoR attached. *Acceptance:*
seeded regressions reverted within 5 minutes of detection; issue contains
full diagnostic context.

**PR-047** — Merge audit bundle. PoR + provenance ledger + shadow results
+ canary results + revert history, exportable as a signed bundle.
*Acceptance:* third party verifies the entire merge decision offline.

## Phase 9 — Full autonomy (weeks 69–80)

**PR-048** — S5 merge protocol (quorum). Capability PRs require reviewer
quorum: Adversarial Twin + Consensus Engine (≥3 families) + deterministic
checker. All must agree. *Acceptance:* quorum approves ≥90% of valid
capability PRs, rejects 100% of seeded invalid ones.

**PR-049** — Constitution-as-code. Self-modification rules are versioned
code; modifiable only via high-quorum PR type; current constitution pinned
and versioned. *Acceptance:* a normal PR cannot alter the constitution; a
high-quorum PR can; changes attested in PoR.

**PR-050** — Trust-ladder promotion criteria. Formal S0→S1→…→S5 criteria
measured from the event log: merge success, revert rate, regression rate,
PoR validity, budget health. Promotion requires statistical significance;
demotion is automatic. *Acceptance:* every promotion/demotion recorded;
system cannot advance itself.

**PR-051** — Recursive improvement of the self-merge pipeline itself. The
evolution engine can propose changes to the self-merge pipeline (review
rubric, quorum thresholds, budget parameters) — subject to the S5 quorum
gate. *Acceptance:* a proposed pipeline change is evaluated by the current
pipeline before adoption; merge success rate measurably improves over time.

**PR-052** — Public S5 attestation feed. Signed, append-only feed of every
autonomous merge (PoR hash, repo state hash, timestamp, outcome).
*Acceptance:* feed verifiable offline; gaps detectable; feed
content-addressed.

**PR-053** — Kill switch (software and hardware).
`resenhex-vibecodex merge halt` halts all autonomous merging immediately;
optional GPIO hardware trigger; restart requires signed operator action.
*Acceptance:* halt immediate and logged; restart requires operator
signature; system cannot restart itself.

**PR-054** — S5 readiness self-assessment. Continuous readiness report:
current stage, budget, circuit breaker state, PoR validity rate,
capability regression count. Refuses to advance without a green report.
*Acceptance:* readiness report accurate and published.

**PR-055** — First fully autonomous capability merge. The milestone PR.
Vibecodex opens a capability-expanding PR (e.g. a new tool), reviews it with
the twin, gets quorum from three model families, validates in shadow and
canary, merges to `main`, deploys, emits the PoR — with no human in the
loop except the kill-switch holder. *Acceptance:* end-to-end autonomous
capability merge completes; PoR verifies; no regressions; kill switch never
triggered.

---

## Milestone summary

| Milestone | PRs | What it proves |
|---|---|---|
| **M0 — Fork** | 001–003 | The fork builds, syncs with upstream, and has a benchmark baseline. |
| **M1 — Contracts & auction** | 004–008 | Goals are frozen before planning; intents are awarded by ROI, not first-claim. |
| **M2 — Verification** | 009–012 | Results are falsified by an isolated adversary before acceptance. |
| **M3 — Learning** | 013–019 | The system improves from experience without weight updates. |
| **M4 — OPSEC restraint** | 020 | Forensic footprint is a first-class, budgeted limit. |
| **M5 — Synthesis** | 021–022 | The system generates tools and vulnerability hypotheses it did not have, inside authorized scope. |
| **M6 — Federation** | 023–027 | Multiple nodes coordinate with enforced economics and no central controller. |
| **M7 — Self-PR** | 028–036 | The system opens, describes, reviews, and iterates its own PRs. |
| **M8 — Self-merge (bounded)** | 037–047 | The system merges non-capability PRs autonomously, with PoR, budget, circuit breaker, and auto-revert. |
| **M9 — Full autonomy** | 048–055 | The system merges all PRs under quorum, governs itself by constitution-as-code, and retains only a kill switch. |

## Non-goals (explicit)

- **No rewrite of ARTEX.** The dual graphs, MITM proxy, approval gates, and
  `go:embed` frontend are inherited.
- **No silent autonomy escalation.** Every trust-ladder promotion is
  recorded, attested, reversible. The system cannot advance itself.
- **No unverifiable "done."** If a contract requires a proof and no checker
  exists, the result is `unverifiable`, not `success`.
- **No central controller in federation mode.** Peer-to-peer only.
- **No hidden kill switch.** Operator halt is always available, immediate,
  logged. The system cannot disable it.
- **No evasion, no payload tooling, no refusal bypass.** See the descoped
  list at the top. Model refusals surface to the operator as errors;
  detectability estimates constrain what runs, never how it hides.

---

*ARTEX keeps the receipts. Vibecodex keeps improving.*
