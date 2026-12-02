package synthesis

import (
	"context"
	"time"

	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/contract"
)

// ToolSpec is the typed specification a synthesized tool must satisfy:
// inputs, outputs, pre/postconditions drawn from the goal contract.
type ToolSpec struct {
	ID             string        `json:"id"`
	IntentID       string        `json:"intent_id"`
	ContractID     string        `json:"contract_id"`
	Inputs         []string      `json:"inputs"`
	Outputs        []string      `json:"outputs"`
	Postconditions []string      `json:"postconditions"`
	Deadline       time.Duration `json:"deadline"`
}

// Tool is a validated, registered capability.
type Tool interface {
	ID() string
	Version() string
	Run(ctx context.Context, args []byte) ([]byte, error)
	Tests() ([]byte, error)
}

// Fitness scores a candidate tool against the contract.
type Fitness interface {
	Score(ctx context.Context, spec ToolSpec, candidate []byte) (float64, error)
}

// Synthesizer evolves a tool for an intent no registered tool satisfies.
// Candidates are validated in a sandbox before registration.
type Synthesizer interface {
	Synthesize(ctx context.Context, spec ToolSpec, fitness Fitness) (Tool, error)
}

// Hypothesis is a candidate vulnerability with its predicted behavior and
// a differential probe plan.
type Hypothesis struct {
	ID         string   `json:"id"`
	Surface    string   `json:"surface"`
	Predicted  string   `json:"predicted"`
	ProbePlan  []string `json:"probe_plan"`
	Confidence float64  `json:"confidence"`
}

// ProbeResult distinguishes vulnerable from patched behavior.
type ProbeResult struct {
	Vulnerable bool    `json:"vulnerable"`
	Evidence   string  `json:"evidence"`
	Confidence float64 `json:"confidence"`
}

// HypothesisEngine proposes and differentially probes vulnerability
// hypotheses within the authorized scope of the goal contract.
type HypothesisEngine interface {
	Propose(ctx context.Context, surface []byte, c contract.Contract) ([]Hypothesis, error)
	Probe(ctx context.Context, h Hypothesis, c contract.Contract) (ProbeResult, error)
}
