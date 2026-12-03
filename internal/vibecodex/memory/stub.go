package memory

import (
	"context"

	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/contract"
)

// Stub is the placeholder implementation wired until PR-013..PR-018 land.
type Stub struct{}

// AddEpisode implements CausalGraph.
func (Stub) AddEpisode(ctx context.Context, ep Episode) error { return contract.ErrNotImplemented }

// AddEdge implements CausalGraph.
func (Stub) AddEdge(ctx context.Context, from, to string, kind EdgeKind) error {
	return contract.ErrNotImplemented
}

// Query implements CausalGraph.
func (Stub) Query(ctx context.Context, q Query) ([]string, error) {
	return nil, contract.ErrNotImplemented
}

// Compile implements SkillCompiler.
func (Stub) Compile(ctx context.Context, ep Episode) (Skill, error) {
	return nil, contract.ErrNotImplemented
}

// Mine implements AntiPatternMiner.
func (Stub) Mine(ctx context.Context, failed []Episode) ([]AntiPattern, error) {
	return nil, contract.ErrNotImplemented
}

// Consolidate implements Consolidator.
func (Stub) Consolidate(ctx context.Context) (ConsolidationReport, error) {
	return ConsolidationReport{}, contract.ErrNotImplemented
}

// Competence implements SelfModel.
func (Stub) Competence(subject string) (mean, stddev float64, ok bool) {
	return 0, 0, false
}

// Calibration implements SelfModel.
func (Stub) Calibration(subject string) (float64, bool) { return 0, false }

// DetectionProbability implements SelfModel.
func (Stub) DetectionProbability(subject string) (float64, bool) { return 0, false }

// Update implements SelfModel.
func (Stub) Update(ctx context.Context, ep Episode, c contract.Contract) error {
	return contract.ErrNotImplemented
}

var (
	_ CausalGraph      = (*Stub)(nil)
	_ SkillCompiler    = (*Stub)(nil)
	_ AntiPatternMiner = (*Stub)(nil)
	_ Consolidator     = (*Stub)(nil)
	_ SelfModel        = (*Stub)(nil)
)
