package contract

import "context"

// Stub is the placeholder implementation wired until PR-004/PR-005 land.
type Stub struct{}

// Parse implements Parser.
func (Stub) Parse(ctx context.Context, raw []byte) (Contract, error) {
	return nil, ErrNotImplemented
}

// Compile implements Compiler.
func (Stub) Compile(ctx context.Context, goal string) (Contract, error) {
	return nil, ErrNotImplemented
}

var (
	_ Parser   = (*Stub)(nil)
	_ Compiler = (*Stub)(nil)
)
