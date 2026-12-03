// Package auction defines the Intent Auction, the World-Model Rollout
// engine and the Probe Planner.
//
// Instead of first-claim dispatch, bidders propose (value, cost,
// confidence, detection_risk, collateral_cost) for each intent and the
// auctioneer awards by return on investment, subject to the goal
// contract's budgets. When the world model's rollout confidence is below
// threshold, the probe planner designs a reversible action that maximizes
// information gain per unit cost instead of committing.
//
// Implemented by PR-006 (rollout), PR-007 (auction) and PR-008 (probe
// planner). This genesis PR ships only the interfaces and a stub.
package auction
