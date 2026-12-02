package synthesis

import (
	"context"

	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/contract"
)

// Stub is the placeholder implementation wired until PR-021/PR-022 land.
type Stub struct{}

// Synthesize implements Synthesizer.
func (Stub) Synthesize(ctx context.Context, spec ToolSpec, fitness Fitness) (Tool, error) {
	return nil, contract.ErrNotImplemented
}

// Propose implements HypothesisEngine.
func (Stub) Propose(ctx context.Context, surface []byte, c contract.Contract) ([]Hypothesis, error) {
	return nil, contract.ErrNotImplemented
}

// Probe implements HypothesisEngine.
func (Stub) Probe(ctx context.Context, h Hypothesis, c contract.Contract) (ProbeResult, error) {
	return ProbeResult{}, contract.ErrNotImplemented
}

var (
	_ Synthesizer      = (*Stub)(nil)
	_ HypothesisEngine = (*Stub)(nil)
)
