# TODO

- PR-007 — Wire BeforeDispatch into the intent dispatch path behind the
  vibecodex build tag (auction + OPSEC governor).
- PR-009 — Wire AfterVerify into the finding acceptance path (twin +
  consensus).
- PR-018 — Wire AfterGoal to the sleep consolidation trigger.
- PR-035 — Wire OnEvolutionProposal to the self-merge pipeline entry.

Until then, no upstream engine file imports this package; the engine loop
is untouched.
