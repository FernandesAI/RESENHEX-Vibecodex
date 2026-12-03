# Benchmark harness (PR-003)

A reproducible corpus of primitives with per-primitive pass/fail. This is
the fork's equivalence and regression baseline: the baseline proves the
harness runs green on **upstream ARTEX**, and the same corpus runs green on
the fork **with and without** `-tags vibecodex`, proving the autonomy-layer
stubs never regress behavior. Implements Phase 0's PR-003; tracked by
issue #5.

## Design

Two properties drive every choice:

1. **Upstream-green.** The corpus must run unmodified on upstream ARTEX.
   Therefore `benchmarks/` is **stdlib-only and imports nothing from the
   module it lives in** — it compiles byte-identically on both sides of the
   fork boundary.
2. **Determinism.** The fixture is an in-process `httptest` server whose
   responses are a pure function of the request (bearer tokens are random
   but behaviorally identical), so two consecutive runs must agree exactly.
   `bash benchmarks/run.sh --twice-identical` enforces this.

Layout:

| File | Purpose |
|---|---|
| `benchmarks/fixture_test.go` | Deterministic HTTP fixture + open/closed port primitives |
| `benchmarks/harness_test.go` | Corpus, runner, seeded-failure and baseline logic |
| `benchmarks/baseline.json` | The set of primitives that must pass |
| `benchmarks/run.sh` | Runner: default / `--twice-identical` / `--seed-failure` / `--update-baseline` |

## Corpus categories (issue #5)

- **HTTP-heavy** (`http_*`): GET, JSON API, basic auth, redirect, cookie
  flow, header echo.
- **Service enumeration** (`service_enum_*`): open-port and refused-port
  TCP checks against loopback.
- **Cloud IAM** (`iam_*`): a simulated policy endpoint allowing only
  `s3:ListBucket` / `s3:GetObject`; deny-by-default otherwise.
- **Identity** (`identity_*`): OAuth-style password grant, bearer-token
  authorization, forged-token rejection, bad-credential rejection.

## Running

```bash
make bench                        # one green run
make bench TAGS=vibecodex         # stubs do not regress the corpus
bash benchmarks/run.sh --twice-identical
bash benchmarks/run.sh --seed-failure    # proves failures exit non-zero
```

No Postgres is needed: everything runs against the in-process fixture,
which is why CI can run it as its own lightweight job.

Environment knobs used by the tests and runner:

- `BENCH_OUT=<file>` — write per-primitive JSON results (id, kind, status,
  duration).
- `BENCH_SEED_FAILURE=<id>` — force one primitive to report `fail`; the
  harness exits non-zero. This makes the *failure path itself* a tested
  surface: if the harness ever loses the ability to detect a regression,
  `--seed-failure` turns CI red.

## Baseline

`baseline.json` lists every primitive that must pass. `TestCorpus` fails if
any case fails or if a baseline entry no longer has a matching case
(harness/baseline drift). Regenerate only with a fully green run:

```bash
bash benchmarks/run.sh --update-baseline
```

## Adding a primitive

1. Add the case to `corpus()` in `benchmarks/harness_test.go` with a unique
   `ID` and a `Run func(base string) error`.
2. Add the endpoint (if needed) to `newFixtureHandler()` in
   `benchmarks/fixture_test.go` — deterministic responses only.
3. Run `bash benchmarks/run.sh --update-baseline` and include the baseline
   change in the same PR.

## Issue-closure integration

`.github/issue-manifests/issue-5.yml` gates issue #5 on this harness: it
stayed dormant while `benchmarks/run.sh` was absent, and activates on this
PR's merge — the Verified Closure solver then re-runs `make bench`,
`make bench TAGS=vibecodex`, and `--twice-identical` against the merge
commit before closing the issue with evidence. See `docs/solver/README.md`.
