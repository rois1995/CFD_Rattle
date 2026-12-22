# Milestone Record: P0-B (Phase 0 `f64` Smoke & Shared `verified_build.sh` — Item b)

## Implementer
- Model family: Gemini (Antigravity)
- Gate reviewer family: `codex` (distinct model family per `docs/PROCESS.md` independence rule)

## Base SHA
`db946dc`

## Proposal

### Scope
Deliver Phase 0 exit item **(b)** (minimal `f64` crate with nontrivial floating-point contracts, compiled `-O3` with whole-program verdict and zero axioms) from `PROPOSAL.md` §5, and extract the shared verified-build pipeline into `scripts/verified_build.sh` so subsequent milestones invoke it in one line. Files in scope:
- `scripts/verified_build.sh` (shared clean-cache, 2-core, zero/policy-checked axiom verified-build runner).
- `phase0/float_smoke/{BUILD.bazel,src/main.rt,specs/Lib.antt,proofs/Lib.antt}`.

Out of scope: SIMD/threading (`P0-E`), Phase 0A translation, `docs/STATUS.md` updates (deferred until implementation acceptance), and any edit to `rattle/`, `scripts/review.sh`, `reviews/REVIEWER_PROMPT.md`, or `docs/PROCESS.md`.

### Target `docs/BLOCKS.md` Cells
- **None** — this milestone uses the approved **Phase 0 anti-drift exception** in `docs/PROCESS.md` (*"Phase 0 and Phase 0A are the only approved exceptions"*).
- `docs/STATUS.md` target: Phase 0 stays `Planned` until all Phase 0 items (a)–(e) pass; `P0-B` acceptance will be recorded in the Phase 0 `Notes` column after the implementation gate passes.

### Exact Claims and Assumptions
1. **Shared verified-build script (`scripts/verified_build.sh`):**
   - Usage: `scripts/verified_build.sh <bazel_target> <binary_relpath>` (requires `source scripts/env.sh` when invoked standalone, or sources `scripts/env.sh` itself so `.toolchain/local.bazelrc` is guaranteed present).
   - Runs `test -x rattle/rattle/build/rattle`, `taskset -c 0,1 bazel --nohome_rc --nosystem_rc shutdown`, `taskset -c 0,1 bazel --nohome_rc --nosystem_rc clean`, and `taskset -c 0,1 bazel --nohome_rc --nosystem_rc build --disk_cache= --remote_cache= --define checked=off --lockfile_mode=off <bazel_target>`.
   - Never passes `--noworkspace_rc` or `--ignore_all_rc_files`, preserving `.bazelrc` → `.toolchain/local.bazelrc` so caches stay on `/media/rausa/4TB` (not `/home`).
   - Verifies `test -x bazel-bin/<binary_relpath>`, `test -x bazel-bin/<binary_relpath>.verdict`, `test ! -e bazel-bin/<binary_relpath>.verdict.axioms`, rejects any build-log match for `(this verdict is conditional|may use these axioms|Prim\.Axiom\.|coded\.Choice\.|axioms?:)`, and executes `taskset -c 0,1 bazel-bin/<binary_relpath>`.
2. **Whole-program verified `-O3` `f64` binary (`phase0/float_smoke/BUILD.bazel`):**
   - Exact canonical `rattle_binary(name = "float_smoke", o3 = True, fallback = False, deps = ["@rattle//library/std"])` (default `proved = True`, no `unproved`, no `axioms`, no `cc_deps`/`rust_deps`).
   - As in `P0-A`, `fallback = False` passes `--no-fallback` (`rattle/rattle/bazel/rules.bzl:182-183`), so a passing verdict requires an empty whole-build retry list (`proved.rt:159-165`), while per-function backend notes may still appear and are preserved in the replay log. Upstream stdlib `unproved` modules (`core`, `alloc`, `std`) are excluded from runtime-reachable bodies by the whole-program verdict.
3. **Exact `f64` contracts (`phase0/float_smoke/src/main.rt`, `#![targets("x86_64-linux")]`, `#![total]`):**
   - `add_bounded_f64(a: f64, b: f64) -> f64`:
     - `requires`: `a` and `b` are finite `binary64` floats with `|real a| ≤ 1024` and `|real b| ≤ 1024` (satisfiable witness: `a = 1.5`, `b = 2.5`).
     - `ensures`: `result` is finite (`IsFinite result`), equals `RattleIeee.Arithmetic.add binary64 a b`, and satisfies the quantitative exact-real rounding bound `|real result - (real a + real b)| ≤ 2⁻⁴²` (derived from `|real a + real b| ≤ 2048 = 2¹¹` and binary64 round-to-nearest-even half-ULP bound $\frac{1}{2}\operatorname{ulp}(2^{11}) = 2^{11 - 52 - 1} = 2^{-42}$, ruling out NaN, infinity, and unquantified rounding error).
   - `sqrt_nonneg_f64(x: f64) -> f64`:
     - `requires`: `x` is a finite `binary64` float with `0 ≤ real x` (satisfiable witness: `x = 4.0`).
     - `ensures`: `result` is finite (`IsFinite result`) and equals `RattleIeee.Arithmetic.sqrt binary64 x` (proving both NaN-freedom and finiteness of `f64::sqrt`).
   - `main() -> u8`:
     - No precondition; `ensures { result ≡ 0 }`. Evaluates `s = add_bounded_f64(1.5, 2.5)` and `r = sqrt_nonneg_f64(s)`, returning `0` iff `s == 4.0 && r == 2.0`.
4. **Axioms:** Empty set (`∅`).
5. **Assumptions & TCB (`docs/TCB.md`):** Standard Rattle TCB (x86-64-v3 Linux 6.18, default round-to-nearest-even FP mode, trusted frontend, AnTT kernel/elaborator, bootstrapped `rattle/rattle/build/rattle`; stack/heap aborts not excluded by `IsCompiledFrom`, confirmed by running the binary).
6. **No numerical floors, clipping, or fallback fluxes** are introduced.
7. **No owner-only decisions** (`docs/PROCESS.md`) are required.

### Failure Cases
- Missing `rattle/rattle/build/rattle` or non-canonical `phase0/float_smoke/BUILD.bazel` fails the `check` block.
- Dropping finiteness or `0 ≤ real x` from `sqrt_nonneg_f64` leaves an unproved NaN-freedom / finiteness goal and fails `bazel build` (to be executed as a negative test and recorded in Evidence).
- Passing `NaN`, `±∞`, or negative `x` to `sqrt_nonneg_f64` fails caller proof obligations.
- Any axiom emitted in the build log, presence of `float_smoke.verdict.axioms`, missing `float_smoke.verdict`, or non-zero binary exit fails `scripts/verified_build.sh`.

### Check Commands
```check
bash -n scripts/verified_build.sh
test -x scripts/verified_build.sh
diff -u - phase0/float_smoke/BUILD.bazel <<'EOF'
load("@rattle//bazel:rules.bzl", "rattle_binary")

rattle_binary(
    name = "float_smoke",
    o3 = True,
    fallback = False,
    deps = ["@rattle//library/std"],
)
EOF
scripts/verified_build.sh //phase0/float_smoke:float_smoke phase0/float_smoke/float_smoke
```

## Frozen SHA
*TBD (recorded upon `VERDICT: ACCEPT` of proposal gate)*

## Evidence
*TBD*

## Acceptance
*TBD*
