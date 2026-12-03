package auction

import (
	"context"

	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/contract"
)

// Stub is the placeholder implementation wired until PR-006/PR-007/PR-008
// land.
type Stub struct{}

// Bid implements Bidder.
func (Stub) Bid(ctx context.Context, intent Intent, c contract.Contract, self SelfModelView) ([]Bid, error) {
	return nil, contract.ErrNotImplemented
}

// Award implements Auctioneer.
func (Stub) Award(ctx context.Context, intent Intent, bids []Bid, c contract.Contract) (Bid, error) {
	return Bid{}, contract.ErrNotImplemented
}

// Predict implements WorldModel.
func (Stub) Predict(ctx context.Context, state State, action Action) (Distribution, error) {
	return nil, contract.ErrNotImplemented
}

// Rollout implements WorldModel.
func (Stub) Rollout(ctx context.Context, state State, actions []Action, sequences int) ([]Distribution, error) {
	return nil, contract.ErrNotImplemented
}

// PlanProbe implements ProbePlanner.
func (Stub) PlanProbe(ctx context.Context, state State, candidates []Action) (Action, error) {
	return nil, contract.ErrNotImplemented
}

var (
	_ Bidder       = (*Stub)(nil)
	_ Auctioneer   = (*Stub)(nil)
	_ WorldModel   = (*Stub)(nil)
	_ ProbePlanner = (*Stub)(nil)
)
