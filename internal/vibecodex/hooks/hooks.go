// Package hooks defines the four integration points between the ARTEX
// engine and the vibecodex autonomy layer.
//
// The engine wiring lands behind the `vibecodex` build tag: with
// `-tags vibecodex`, Active() returns a registry wired to the layer's
// implementations; without the tag, Active() returns nil and the binary
// behaves exactly like upstream ARTEX. This keeps the fork rebaseable and
// the new layer independently testable.
//
// The four hooks:
//
//   - BeforeDispatch(intent, contract, footprint) — auction and OPSEC
//     gate; runs before an intent is claimed by a worker.
//   - AfterVerify(finding, proof) — twin and consensus gate; runs after a
//     worker reports a finding with evidence.
//   - AfterGoal(episode) — sleep consolidation trigger; runs when a goal
//     task finishes.
//   - OnEvolutionProposal(proposal) — self-merge pipeline entry; runs when
//     the system proposes changing itself.
//
// Wiring these into the engine loop is scheduled for Phase 1 (PR-007);
// this genesis PR only defines the interfaces and the tag-gated registry.
package hooks

import (
	"context"

	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/auction"
	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/contract"
	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/memory"
	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/opsec"
	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/twin"
)

// DispatchDecision is the BeforeDispatch ruling.
type DispatchDecision struct {
	Allowed bool   `json:"allowed"`
	Reason  string `json:"reason"`
}

// VerifyVerdict is the AfterVerify ruling.
type VerifyVerdict struct {
	Accepted bool   `json:"accepted"`
	Reason   string `json:"reason"`
}

// Finding is a worker-reported finding with its bound evidence.
type Finding interface {
	ID() string
	Summary() string
}

// BeforeDispatchFunc gates intent dispatch through the auction and the
// OPSEC governor.
type BeforeDispatchFunc func(ctx context.Context, intent auction.Intent, c contract.Contract, fp opsec.Footprint) (DispatchDecision, error)

// AfterVerifyFunc gates finding acceptance through the adversarial twin
// and the consensus engine.
type AfterVerifyFunc func(ctx context.Context, finding Finding, proof twin.Proof) (VerifyVerdict, error)

// AfterGoalFunc triggers sleep consolidation after a goal finishes.
type AfterGoalFunc func(ctx context.Context, ep memory.Episode) error

// OnEvolutionProposalFunc routes self-modification proposals into the
// self-merge pipeline.
type OnEvolutionProposalFunc func(ctx context.Context, proposal []byte) error

// Registry holds the hook functions the engine may call. A nil function
// means "hook disabled".
type Registry struct {
	BeforeDispatch      BeforeDispatchFunc
	AfterVerify         AfterVerifyFunc
	AfterGoal           AfterGoalFunc
	OnEvolutionProposal OnEvolutionProposalFunc
}

// Enabled reports whether the vibecodex layer is compiled in.
func Enabled() bool { return active != nil }

// Active returns the wired hook registry, or nil when the binary is built
// without `-tags vibecodex`.
func Active() *Registry { return active }
