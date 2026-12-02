package auction

import (
	"context"

	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/contract"
)

// Intent is a unit of planned work the auction scores and awards.
type Intent interface {
	ID() string
	Kind() string
	Summary() string
}

// State is a snapshot of the exploration graph used by the world model.
type State interface {
	Fingerprint() string
}

// Action is a candidate intent execution whose outcome the world model
// predicts.
type Action interface {
	IntentID() string
	Reversible() bool
}

// Distribution is a probability distribution over next states plus cost.
type Distribution interface {
	Sample(n int) []Outcome
	Confidence() float64
}

// Outcome is one simulated next state with its predicted cost.
type Outcome interface {
	NextState() State
	Cost() float64
}

// Bid is one bidder's valuation of an intent.
type Bid struct {
	IntentID       string  `json:"intent_id"`
	Value          float64 `json:"value"`
	Cost           float64 `json:"cost"`
	Confidence     float64 `json:"confidence"`
	DetectionRisk  float64 `json:"detection_risk"`
	CollateralCost float64 `json:"collateral_cost"`
}

// SelfModelView is the slice of the self-model a bidder bids from:
// per-tool and per-skill competence, calibration and detection estimates.
type SelfModelView interface {
	Competence(subject string) (mean, stddev float64, ok bool)
	DetectionProbability(subject string) (float64, bool)
}

// Bidder proposes bids for an intent. Bidders may be tool registries,
// skills, or self-model informed heuristics.
type Bidder interface {
	Bid(ctx context.Context, intent Intent, c contract.Contract, self SelfModelView) ([]Bid, error)
}

// Auctioneer awards an intent to the best bid by ROI, subject to the
// contract budgets. Rejects awards that would exceed a budget.
type Auctioneer interface {
	Award(ctx context.Context, intent Intent, bids []Bid, c contract.Contract) (Bid, error)
}

// WorldModel predicts the distribution over next states and cost for an
// action. Backends: tabular, LLM-simulated, hybrid.
type WorldModel interface {
	Predict(ctx context.Context, state State, action Action) (Distribution, error)
	Rollout(ctx context.Context, state State, actions []Action, sequences int) ([]Distribution, error)
}

// ProbePlanner designs a reversible action that maximizes information gain
// per cost when rollout confidence is below threshold.
type ProbePlanner interface {
	PlanProbe(ctx context.Context, state State, candidates []Action) (Action, error)
}
