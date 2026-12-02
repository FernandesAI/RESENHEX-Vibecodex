package memory

import (
	"context"
	"time"

	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/contract"
)

// EdgeKind enumerates causal edge types beyond ARTEX's dual graphs.
type EdgeKind string

const (
	EdgeCauses       EdgeKind = "causes"
	EdgeDo           EdgeKind = "do(X)"
	EdgeContradicts  EdgeKind = "contradicts"
	EdgeConfirms     EdgeKind = "confirms"
	EdgePropagatesIn EdgeKind = "propagates_in"
)

// Episode is one completed goal execution with its full trace.
type Episode interface {
	ID() string
	ContractID() string
	Outcome() string
	Trace() ([]byte, error)
	FinishedAt() time.Time
}

// Query is a small causal query (3-hop style traversals with edge-kind
// filters).
type Query struct {
	Root     string     `json:"root"`
	Edges    []EdgeKind `json:"edges,omitempty"`
	MaxHops  int        `json:"max_hops"`
	Received time.Time  `json:"as_of,omitempty"`
}

// CausalGraph stores episodes and causal edges with adjacency indexing.
type CausalGraph interface {
	AddEpisode(ctx context.Context, ep Episode) error
	AddEdge(ctx context.Context, from, to string, kind EdgeKind) error
	Query(ctx context.Context, q Query) ([]string, error)
}

// Skill is a typed, versioned, parametric capability compiled from a
// successful trace, with generated tests and a registered version.
type Skill interface {
	ID() string
	Version() string
	Parameters() []string
	Tests() ([]byte, error)
}

// SkillCompiler compiles successful traces into skills.
type SkillCompiler interface {
	Compile(ctx context.Context, ep Episode) (Skill, error)
}

// AntiPattern is a negative skill: it lowers (never blocks) the expected
// value of matched intents.
type AntiPattern interface {
	ID() string
	Matches(intent string) bool
	Penalty() float64
}

// AntiPatternMiner compiles failed traces into anti-patterns.
type AntiPatternMiner interface {
	Mine(ctx context.Context, failed []Episode) ([]AntiPattern, error)
}

// ConsolidationReport summarizes one sleep cycle: replayed episodes,
// distilled skills, pruned memory, surfaced contradictions, dreamed
// counterfactuals.
type ConsolidationReport struct {
	Replayed        int      `json:"replayed"`
	SkillsDistilled int      `json:"skills_distilled"`
	Pruned          int      `json:"pruned"`
	Contradictions  []string `json:"contradictions"`
	Counterfactuals int      `json:"counterfactuals"`
}

// Consolidator runs sleep consolidation between goals. Contradictions are
// surfaced, not silently resolved.
type Consolidator interface {
	Consolidate(ctx context.Context) (ConsolidationReport, error)
}

// SelfModel estimates per-task, per-tool, per-skill and per-TTP
// competence, calibration and detection probability. The auction bids
// from this model.
type SelfModel interface {
	Competence(subject string) (mean, stddev float64, ok bool)
	Calibration(subject string) (float64, bool)
	DetectionProbability(subject string) (float64, bool)
	Update(ctx context.Context, ep Episode, c contract.Contract) error
}
