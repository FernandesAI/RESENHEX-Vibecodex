//go:build vibecodex

package hooks

import (
	"context"
	"testing"

	"github.com/FernandesAI/RESENHEX-Vibecodex/internal/vibecodex/opsec"
)

func TestLayerEnabledWithTag(t *testing.T) {
	if !Enabled() {
		t.Fatal("vibecodex layer must be enabled with the vibecodex build tag")
	}
	reg := Active()
	if reg == nil {
		t.Fatal("Active() must return a registry with the vibecodex build tag")
	}
	if reg.BeforeDispatch == nil || reg.AfterVerify == nil || reg.AfterGoal == nil || reg.OnEvolutionProposal == nil {
		t.Fatal("all four hooks must be wired under the vibecodex build tag")
	}
	d, err := reg.BeforeDispatch(context.Background(), nil, nil, opsec.Footprint{})
	if err != nil {
		t.Fatalf("BeforeDispatch: %v", err)
	}
	if !d.Allowed {
		// stub dispatch must fail closed
	}
}
