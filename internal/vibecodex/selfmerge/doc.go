// Package selfmerge defines the bounded self-modification pipeline: the
// trust ladder (S0-S5), the Reversibility Budget, Proof-of-Review,
// Shadow-Then-Promote, behavioral-fingerprint signing, the circuit
// breaker, the kill switch and Constitution-as-Code.
//
// Every mechanism here is a brake. The system cannot advance its own
// trust tier; promotion criteria are measured from the event log and
// require statistical significance. Autonomous merges spend reversibility
// budget, land on a shadow branch first, carry a cryptographic
// Proof-of-Review, and are auto-reverted on post-merge regression. N
// reverts in M hours trip the circuit breaker; only a signed operator
// action can reset it. The kill switch halts autonomous merging
// immediately and cannot be disabled by the system. Self-modification
// rules are versioned code (Constitution-as-Code) modifiable only via a
// high-quorum PR type.
//
// Implemented by the Phase 8 and Phase 9 PRs in ROADMAP.md. This genesis
// PR ships only the interfaces and a stub.
package selfmerge
