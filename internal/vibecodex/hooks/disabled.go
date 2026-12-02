//go:build !vibecodex

package hooks

// active is nil without the vibecodex build tag: the binary behaves
// exactly like upstream ARTEX and no hook is ever called.
var active *Registry
