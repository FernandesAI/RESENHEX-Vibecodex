package opsec

import (
	"context"

	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/auction"
	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/contract"
)

// Footprint is the accumulated forensic footprint of a running task.
type Footprint struct {
	Detections  float64 `json:"detections"`   // estimated detection events so far
	Collateral  float64 `json:"collateral"`   // estimated harm to non-targets so far
	NoiseEvents int64   `json:"noise_events"` // volume of observable side effects
	SharedInfra int     `json:"shared_infra"` // touches on non-owned shared infrastructure
}

// Delta is the footprint one intent is estimated to add.
type Delta struct {
	Detections  float64 `json:"detections"`
	Collateral  float64 `json:"collateral"`
	NoiseEvents int64   `json:"noise_events"`
	SharedInfra int     `json:"shared_infra"`
	Estimator   string  `json:"estimator"` // which model produced this delta
}

// Tracker observes planned and executed actions and maintains the
// footprint snapshot.
type Tracker interface {
	Observe(ctx context.Context, action auction.Action, d Delta) error
	Snapshot(ctx context.Context) (Footprint, error)
}

// Decision is the governor's ruling on an intent.
type Decision struct {
	Allowed bool   `json:"allowed"`
	Reason  string `json:"reason"`
}

// Governor evaluates an intent against the contract budgets and the
// current footprint. Intents that would exceed the detection budget or
// the collateral budget are rejected, not reshaped.
type Governor interface {
	Evaluate(ctx context.Context, intent auction.Intent, d Delta, c contract.Contract, fp Footprint) (Decision, error)
}

// BlastRadiusMinimizer proposes a lower-collateral variant of a plan
// (narrower scope, read-only substitutes, staged confirmation).
type BlastRadiusMinimizer interface {
	Minimize(ctx context.Context, intent auction.Intent) (auction.Action, bool, error)
}
