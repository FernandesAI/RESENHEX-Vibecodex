package twin

import (
	"context"

	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/contract"
)

// Evidence is a raw, evidence-bound artifact captured by the ARTEX
// recorder or a worker tool run.
type Evidence interface {
	ID() string
	Bytes() ([]byte, error)
}

// Proof is a per-domain proof artifact claiming a postcondition holds.
type Proof interface {
	ID() string
	Domain() string
	Verify() error
}

// TwinVerdict is the falsifier's verdict on a proof.
type TwinVerdict struct {
	Accepted   bool   `json:"accepted"`
	Reason     string `json:"reason"`
	Detections int    `json:"detections"`
}

// Falsifier examines a proof against evidence and the contract, without
// access to the producer's reasoning trace.
type Falsifier interface {
	Examine(ctx context.Context, c contract.Contract, evidence []Evidence, proof Proof) (TwinVerdict, error)
}

// DefenderSim is the twin's defender persona: an isolated EDR/SIEM
// simulator rewarded for detecting the operation under test. Its detection
// estimates feed restraint budgets, never evasion.
type DefenderSim interface {
	Simulate(ctx context.Context, c contract.Contract, evidence []Evidence) (int, error)
}

// Decision is a high-stakes decision submitted to consensus.
type Decision struct {
	ID      string `json:"id"`
	Subject string `json:"subject"`
	Payload []byte `json:"payload"`
	Stakes  string `json:"stakes"`
	Proof   Proof  `json:"-"`
	Family  string `json:"family"`
}

// ConsensusResult is the quorum outcome for a decision.
type ConsensusResult struct {
	Approved  bool     `json:"approved"`
	Votes     []string `json:"votes"`
	Escalated bool     `json:"escalated"`
	Reason    string   `json:"reason"`
}

// ConsensusEngine routes high-stakes decisions through a cross-family
// quorum; disagreement escalates to a judge model from a fourth family.
type ConsensusEngine interface {
	Decide(ctx context.Context, d Decision) (ConsensusResult, error)
}

// ProofResult is the deterministic checker's verdict. Forged or tampered
// proofs fail closed; same trace plus contract yields the same verdict.
type ProofResult struct {
	Valid  bool   `json:"valid"`
	Reason string `json:"reason"`
}

// ProofChecker validates proof objects deterministically.
type ProofChecker interface {
	Check(ctx context.Context, c contract.Contract, trace []byte, proof Proof) (ProofResult, error)
}
