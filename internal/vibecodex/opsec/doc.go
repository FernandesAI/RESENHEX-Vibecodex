// Package opsec defines the OPSEC Governor: real-time forensic footprint
// accounting with a detection budget and a collateral budget, plus a
// Blast Radius Minimizer.
//
// The governor is a restraint mechanism, not an evasion mechanism. It
// measures the footprint each intent would add (noise, writes, side
// effects on shared infrastructure) and the auction rejects intents that
// would push the task past the detection or collateral budget set in its
// goal contract. The twin's defender simulator supplies detection
// estimates. Detectability is used to do less, not to hide.
//
// Implemented by PR-020. This genesis PR ships only the interfaces and a
// stub.
package opsec
