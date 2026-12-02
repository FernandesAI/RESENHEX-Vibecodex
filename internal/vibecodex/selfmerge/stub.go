package selfmerge

import "context"

// Stub is the placeholder implementation wired until the Phase 8/9 PRs
// land. Safe-by-default: the stub reports S0, a frozen budget, a tripped
// breaker, an engaged kill switch, and rejects proposals.
type Stub struct{}

// Current implements TrustLadder.
func (Stub) Current(ctx context.Context) (Tier, error) { return S0Observe, nil }

// Evaluate implements TrustLadder.
func (Stub) Evaluate(ctx context.Context, events []Event) (Tier, error) {
	return S0Observe, nil
}

// Balance implements ReversibilityBudget.
func (Stub) Balance(ctx context.Context) (float64, error) { return 0, nil }

// Spend implements ReversibilityBudget.
func (Stub) Spend(ctx context.Context, amount float64, reason string) error {
	return nil
}

// Refill implements ReversibilityBudget.
func (Stub) Refill(ctx context.Context, amount float64, reason string) error {
	return nil
}

// Frozen implements ReversibilityBudget.
func (Stub) Frozen(ctx context.Context) (bool, error) { return true, nil }

// Issue implements PorIssuer.
func (Stub) Issue(ctx context.Context, mergeID string, events []Event) (PoR, error) {
	return PoR{}, nil
}

// VerifyPoR implements PorIssuer.
func (Stub) VerifyPoR(ctx context.Context, por PoR) error { return nil }

// Shadow implements ShadowPromoter.
func (Stub) Shadow(ctx context.Context, plan MergePlan) (string, error) {
	return "", nil
}

// Promote implements ShadowPromoter.
func (Stub) Promote(ctx context.Context, shadowBranch string) error { return nil }

// Sign implements FingerprintSigner.
func (Stub) Sign(ctx context.Context, proposal []byte) (string, error) { return "", nil }

// Verify implements FingerprintSigner.
func (Stub) Verify(ctx context.Context, proposal []byte, sig string) error { return nil }

// Tripped implements CircuitBreaker.
func (Stub) Tripped(ctx context.Context) (bool, error) { return true, nil }

// RecordRevert implements CircuitBreaker.
func (Stub) RecordRevert(ctx context.Context, mergeID string) error { return nil }

// Reset implements CircuitBreaker.
func (Stub) Reset(ctx context.Context, operatorSig string) error { return nil }

// Halt implements KillSwitch.
func (Stub) Halt(ctx context.Context, operatorSig string) error { return nil }

// Halted implements KillSwitch.
func (Stub) Halted(ctx context.Context) (bool, error) { return true, nil }

// Load implements Constitution.
func (Stub) Load(ctx context.Context) (string, error) { return "v0", nil }

// CheckProposal implements Constitution.
func (Stub) CheckProposal(ctx context.Context, proposal []byte) (bool, string, error) {
	return false, "stub", nil
}

var (
	_ TrustLadder         = (*Stub)(nil)
	_ ReversibilityBudget = (*Stub)(nil)
	_ PorIssuer           = (*Stub)(nil)
	_ ShadowPromoter      = (*Stub)(nil)
	_ FingerprintSigner   = (*Stub)(nil)
	_ CircuitBreaker      = (*Stub)(nil)
	_ KillSwitch          = (*Stub)(nil)
	_ Constitution        = (*Stub)(nil)
)
