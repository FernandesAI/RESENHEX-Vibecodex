// Package synthesis defines the Genetic Tool Synthesizer and the
// Zero-Day Hypothesis Engine.
//
// When no registered tool satisfies an intent, the synthesizer evolves
// one: seed population from the intent spec, AST crossover and mutation,
// fitness over contract satisfaction, reliability and cost, sandbox
// validation, then skill compilation of the winner. Synthesized tools pass
// the same deterministic proof checker as hand-authored tools.
//
// The Zero-Day Hypothesis Engine generates vulnerability hypotheses from
// observed attack surfaces and distinguishes vulnerable from patched
// behavior with differential probing. It operates only inside the
// authorized scope of a goal contract, and every confirmed hypothesis is
// reported to the operator through the normal finding path.
//
// Implemented by PR-021 (tool synthesis) and PR-022 (hypothesis engine).
// This genesis PR ships only the interfaces and a stub.
package synthesis
