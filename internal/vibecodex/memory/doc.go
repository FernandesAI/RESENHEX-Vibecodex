// Package memory defines the learning substrate: the Causal Memory Graph,
// episodic trace retrieval, the Skill Compiler, the Anti-Pattern Miner,
// Sleep Consolidation and the Self-Model.
//
// The Causal Memory Graph extends ARTEX's dual graphs with causal edges
// (causes / do(X) / contradicts / confirms / propagates_in) so the system
// can run counterfactual planning and assign credit after a failed goal.
// Successful traces compile into typed, versioned, parametric skills with
// generated tests; failed traces compile into anti-patterns that lower -
// never block - the expected value of matched intents. Sleep consolidation
// runs between goals: replay, distill, prune, reconcile, dream
// counterfactuals in a sandbox. The self-model tracks per-task, per-tool,
// per-skill and per-TTP competence, calibration and detection estimates;
// the auction bids from it.
//
// Implemented by PR-013 through PR-018 (plus the PR-019 drift sentinel in
// the skill registry). This genesis PR ships only the interfaces and a
// stub.
package memory
