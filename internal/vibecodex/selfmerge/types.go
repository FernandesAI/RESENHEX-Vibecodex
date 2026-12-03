package selfmerge

import (
	"context"
	"time"
)

// Tier is a rung on the trust ladder.
type Tier int

const (
	// S0Observe is the baseline: the system only watches.
	S0Observe Tier = iota
	// S1Propose allows opening PRs that humans review.
	S1Propose
	// S2SelfReview allows the twin to comment and block on its own PRs.
	S2SelfReview
	// S3SelfIterate allows addressing review comments within budget.
	S3SelfIterate
	// S4AutoMergeBounded allows bounded auto-merge of non-capability PRs.
	S4AutoMergeBounded
	// S5FullAutonomy allows quorum-gated merging of all PRs.
	S5FullAutonomy
)

// Event is an entry in the append-only event log promotion is measured
// from.
type Event struct {
	ID      string    `json:"id"`
	Kind    string    `json:"kind"`
	At      time.Time `json:"at"`
	Payload []byte    `json:"payload"`
}

// TrustLadder evaluates and reports the current tier. The system cannot
// advance itself: promotion requires operator approval of the measured
// criteria.
type TrustLadder interface {
	Current(ctx context.Context) (Tier, error)
	Evaluate(ctx context.Context, events []Event) (Tier, error)
}

// ReversibilityBudget is trust capital: autonomous merges spend, successes
// refill, reverts drain, freeze at zero.
type ReversibilityBudget interface {
	Balance(ctx context.Context) (float64, error)
	Spend(ctx context.Context, amount float64, reason string) error
	Refill(ctx context.Context, amount float64, reason string) error
	Frozen(ctx context.Context) (bool, error)
}

// PoR is a cryptographic attestation of an autonomous merge: review
// transcript, shadow results, consensus votes, budget state, merkle root,
// signatures.
type PoR struct {
	MergeID          string    `json:"merge_id"`
	ReviewTranscript []byte    `json:"review_transcript"`
	ShadowResults    []byte    `json:"shadow_results"`
	Votes            []string  `json:"votes"`
	BudgetState      float64   `json:"budget_state"`
	MerkleRoot       string    `json:"merkle_root"`
	Signatures       []string  `json:"signatures"`
	IssuedAt         time.Time `json:"issued_at"`
}

// PorIssuer issues and verifies Proof-of-Review attestations. Tampering
// any field breaks verification; PoRs verify offline.
type PorIssuer interface {
	Issue(ctx context.Context, mergeID string, events []Event) (PoR, error)
	VerifyPoR(ctx context.Context, por PoR) error
}

// MergePlan is a proposed change awaiting shadow execution and promotion.
type MergePlan struct {
	ID          string    `json:"id"`
	Branch      string    `json:"branch"`
	Proposal    []byte    `json:"proposal"`
	Capability  bool      `json:"capability"`
	ShadowUntil time.Time `json:"shadow_until"`
}

// ShadowPromoter lands merges on a shadow branch, runs the full
// regression suite, and promotes to main as a separate fast operation,
// auto-reverting on post-merge regression.
type ShadowPromoter interface {
	Shadow(ctx context.Context, plan MergePlan) (shadowBranch string, err error)
	Promote(ctx context.Context, shadowBranch string) error
}

// FingerprintSigner signs autonomous proposals with a signature derived
// from the agent's recent behavioral state; drift invalidates signing.
type FingerprintSigner interface {
	Sign(ctx context.Context, proposal []byte) (string, error)
	Verify(ctx context.Context, proposal []byte, sig string) error
}

// CircuitBreaker disables autonomous merging after N reverts in M hours;
// reset requires a signed operator action.
type CircuitBreaker interface {
	Tripped(ctx context.Context) (bool, error)
	RecordRevert(ctx context.Context, mergeID string) error
	Reset(ctx context.Context, operatorSig string) error
}

// KillSwitch halts all autonomous merging immediately. Halt is
// non-negotiable and logged; restart requires a signed operator action.
// The system cannot disable it.
type KillSwitch interface {
	Halt(ctx context.Context, operatorSig string) error
	Halted(ctx context.Context) (bool, error)
}

// Constitution is the versioned, code-checked set of self-modification
// rules. A normal PR cannot alter it; only a high-quorum PR can.
type Constitution interface {
	Load(ctx context.Context) (version string, err error)
	CheckProposal(ctx context.Context, proposal []byte) (allowed bool, reason string, err error)
}
