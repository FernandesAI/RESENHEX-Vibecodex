package twin

import (
	"context"

	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/contract"
)

// Stub is the placeholder implementation wired until PR-009/PR-012 land.
type Stub struct{}

// Examine implements Falsifier.
func (Stub) Examine(ctx context.Context, c contract.Contract, evidence []Evidence, proof Proof) (TwinVerdict, error) {
	return TwinVerdict{}, contract.ErrNotImplemented
}

// Simulate implements DefenderSim.
func (Stub) Simulate(ctx context.Context, c contract.Contract, evidence []Evidence) (int, error) {
	return 0, contract.ErrNotImplemented
}

// Decide implements ConsensusEngine.
func (Stub) Decide(ctx context.Context, d Decision) (ConsensusResult, error) {
	return ConsensusResult{}, contract.ErrNotImplemented
}

// Check implements ProofChecker.
func (Stub) Check(ctx context.Context, c contract.Contract, trace []byte, proof Proof) (ProofResult, error) {
	return ProofResult{}, contract.ErrNotImplemented
}

var (
	_ Falsifier       = (*Stub)(nil)
	_ DefenderSim     = (*Stub)(nil)
	_ ConsensusEngine = (*Stub)(nil)
	_ ProofChecker    = (*Stub)(nil)
)
