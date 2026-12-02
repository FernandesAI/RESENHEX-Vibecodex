// Package contract defines Goal Contracts: the frozen statement of what a
// task may do and what it may spend before the planner emits its first
// intent.
//
// A contract freezes preconditions, postconditions and invariants for a
// natural-language goal, plus hard budgets (tokens, wall-clock, compute,
// detection, collateral), an autonomy tier and an execution window. The
// planner reads the contract; it cannot widen it. Every clause either cites
// a source span or is explicitly marked assumed.
//
// Implemented by PR-004 (schema + deterministic parser) and PR-005
// (LLM-assisted compiler with deterministic validation). This genesis PR
// ships only the interface and a stub.
package contract
