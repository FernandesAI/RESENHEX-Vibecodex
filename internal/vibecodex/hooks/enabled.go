//go:build vibecodex

package hooks

import (
	"context"

	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/auction"
	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/contract"
	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/memory"
	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/opsec"
	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/selfmerge"
	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/twin"
)

// active is wired when the vibecodex build tag is set. Until the
// implementing PRs land, the stubs fail closed: dispatch is blocked,
// findings are rejected, consolidation is a no-op, and proposals are
// refused.
var active = &Registry{
	BeforeDispatch: func(ctx context.Context, intent auction.Intent, c contract.Contract, fp opsec.Footprint) (DispatchDecision, error) {
		return DispatchDecision{Allowed: false, Reason: "vibecodex stub: auction not implemented (PR-007)"}, nil
	},
	AfterVerify: func(ctx context.Context, finding Finding, proof twin.Proof) (VerifyVerdict, error) {
		return VerifyVerdict{Accepted: false, Reason: "vibecodex stub: twin not implemented (PR-009)"}, nil
	},
	AfterGoal: func(ctx context.Context, ep memory.Episode) error {
		return nil
	},
	OnEvolutionProposal: func(ctx context.Context, proposal []byte) error {
		return nil
	},
}

var (
	_ auction.Bidder        = auction.Stub{}
	_ opsec.Governor        = opsec.Stub{}
	_ twin.Falsifier        = twin.Stub{}
	_ memory.SelfModel      = memory.Stub{}
	_ selfmerge.TrustLadder = selfmerge.Stub{}
)
