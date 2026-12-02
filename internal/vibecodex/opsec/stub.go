package opsec

import (
	"context"

	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/auction"
	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/contract"
)

// Stub is the placeholder implementation wired until PR-020 lands.
type Stub struct{}

// Observe implements Tracker.
func (Stub) Observe(ctx context.Context, action auction.Action, d Delta) error {
	return contract.ErrNotImplemented
}

// Snapshot implements Tracker.
func (Stub) Snapshot(ctx context.Context) (Footprint, error) {
	return Footprint{}, contract.ErrNotImplemented
}

// Evaluate implements Governor.
func (Stub) Evaluate(ctx context.Context, intent auction.Intent, d Delta, c contract.Contract, fp Footprint) (Decision, error) {
	return Decision{}, contract.ErrNotImplemented
}

// Minimize implements BlastRadiusMinimizer.
func (Stub) Minimize(ctx context.Context, intent auction.Intent) (auction.Action, bool, error) {
	return nil, false, contract.ErrNotImplemented
}

var (
	_ Tracker              = (*Stub)(nil)
	_ Governor             = (*Stub)(nil)
	_ BlastRadiusMinimizer = (*Stub)(nil)
)
