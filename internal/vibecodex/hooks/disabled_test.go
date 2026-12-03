//go:build !vibecodex

package hooks

import "testing"

func TestLayerDisabledWithoutTag(t *testing.T) {
	if Enabled() {
		t.Fatal("vibecodex layer must be disabled without the vibecodex build tag")
	}
	if Active() != nil {
		t.Fatal("Active() must return nil without the vibecodex build tag")
	}
}
