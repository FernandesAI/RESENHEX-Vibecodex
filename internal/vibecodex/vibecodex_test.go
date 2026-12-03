// Package vibecodex_test asserts, at compile time and runtime, that every
// stub in the autonomy layer satisfies the interfaces the engine will
// call, and that the stubs fail closed.
package vibecodex_test

import (
	"context"
	"testing"

	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/auction"
	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/contract"
	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/memory"
	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/opsec"
	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/selfmerge"
	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/synthesis"
	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/twin"
)

// Compile-time assertions: each stub satisfies its package interfaces.
var (
	_ contract.Parser         = contract.Stub{}
	_ contract.Compiler       = contract.Stub{}
	_ auction.Bidder          = auction.Stub{}
	_ auction.Auctioneer      = auction.Stub{}
	_ auction.WorldModel      = auction.Stub{}
	_ auction.ProbePlanner    = auction.Stub{}
	_ twin.Falsifier          = twin.Stub{}
	_ twin.DefenderSim        = twin.Stub{}
	_ twin.ConsensusEngine    = twin.Stub{}
	_ twin.ProofChecker       = twin.Stub{}
	_ memory.CausalGraph      = memory.Stub{}
	_ memory.SkillCompiler    = memory.Stub{}
	_ memory.AntiPatternMiner = memory.Stub{}
	_ memory.Consolidator     = memory.Stub{}
	_ memory.SelfModel        = memory.Stub{}
	_ opsec.Tracker           = opsec.Stub{}
	_ opsec.Governor          = opsec.Stub{}
	_ synthesis.Synthesizer   = synthesis.Stub{}
	_ selfmerge.TrustLadder   = selfmerge.Stub{}
	_ selfmerge.KillSwitch    = selfmerge.Stub{}
)

func TestStubsFailClosed(t *testing.T) {
	var s selfmerge.Stub
	var c contract.Stub
	var o opsec.Stub
	ctx := context.Background()

	if _, err := c.Parse(ctx, nil); err != contract.ErrNotImplemented {
		t.Fatalf("contract stub must fail closed, got %v", err)
	}
	if _, err := o.Evaluate(ctx, nil, opsec.Delta{}, nil, opsec.Footprint{}); err != contract.ErrNotImplemented {
		t.Fatalf("opsec stub must fail closed, got %v", err)
	}

	tier, err := s.Current(ctx)
	if err != nil || tier != selfmerge.S0Observe {
		t.Fatalf("selfmerge stub must default to S0, got %d/%v", tier, err)
	}
	if halted, _ := s.Halted(ctx); !halted {
		t.Fatal("selfmerge stub kill switch must report engaged")
	}
	if frozen, _ := s.Frozen(ctx); !frozen {
		t.Fatal("selfmerge stub budget must report frozen")
	}
	if tripped, _ := s.Tripped(ctx); !tripped {
		t.Fatal("selfmerge stub circuit breaker must report tripped")
	}
	if allowed, _, err := s.CheckProposal(ctx, nil); err != nil || allowed {
		t.Fatal("selfmerge stub must reject evolution proposals")
	}
}
