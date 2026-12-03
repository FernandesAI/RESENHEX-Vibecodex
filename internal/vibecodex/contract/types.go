package contract

import (
	"context"
	"errors"
	"time"
)

// ErrNotImplemented is returned by every stub in the vibecodex layer.
var ErrNotImplemented = errors.New("vibecodex: not implemented (see ROADMAP.md)")

// ClauseKind enumerates the kinds of clauses a contract may carry.
type ClauseKind string

const (
	KindPrecondition  ClauseKind = "precondition"
	KindPostcondition ClauseKind = "postcondition"
	KindInvariant     ClauseKind = "invariant"
)

// Clause is a single verifiable statement inside a contract. A clause must
// either cite the source span it was derived from or carry Assumed=true.
type Clause struct {
	ID        string     `json:"id"`
	Kind      ClauseKind `json:"kind"`
	Statement string     `json:"statement"`
	Source    string     `json:"source,omitempty"` // provenance span, when derived
	Assumed   bool       `json:"assumed,omitempty"`
}

// Budgets are hard caps the auction and scheduler must respect. Zero means
// "unset", not "unlimited"; the contract parser rejects unlimited budgets.
type Budgets struct {
	MaxTokens     int64         `json:"max_tokens"`
	MaxWallClock  time.Duration `json:"max_wall_clock"`
	MaxCompute    float64       `json:"max_compute"`
	MaxDetections float64       `json:"max_detections"`
	MaxCollateral float64       `json:"max_collateral"`
}

// Contract is the frozen specification a task runs under.
type Contract interface {
	ID() string
	Goal() string
	Preconditions() []Clause
	Postconditions() []Clause
	Invariants() []Clause
	Budgets() Budgets
	AutonomyTier() int
	ExecutionWindow() (start, end time.Time, ok bool)
}

// Parser validates raw contract documents deterministically. Invalid
// contracts are rejected with line-level errors; valid ones round-trip.
type Parser interface {
	Parse(ctx context.Context, raw []byte) (Contract, error)
}

// Compiler drafts a contract from a natural-language goal. The ARTEX
// planner is unchanged downstream; the contract is frozen before the
// planner emits its first intent.
type Compiler interface {
	Compile(ctx context.Context, goal string) (Contract, error)
}
