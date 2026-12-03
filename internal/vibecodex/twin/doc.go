// Package twin defines the Adversarial Twin, the Consensus Engine and the
// deterministic proof checker.
//
// The Adversarial Twin is an isolated falsifier: it sees only the goal
// contract, the proof artifact and raw evidence - never the producer's
// reasoning trace. A defender-simulator persona lets the twin estimate how
// detectable an operation would be, which feeds the opsec governor's
// restraint budgets. The Consensus Engine routes high-stakes decisions
// (capability minting, harness promotion, proof acceptance when the
// deterministic checker is unavailable) through a cross-family model
// quorum, escalating disagreement to a judge model. The deterministic
// proof checker validates per-domain proof objects and fails closed.
//
// Implemented by PR-009 through PR-012. This genesis PR ships only the
// interfaces and a stub.
package twin
