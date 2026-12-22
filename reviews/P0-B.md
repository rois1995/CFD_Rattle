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
`6108f8912a495e91d285d95297cf8c976b3cafec` (accepted by `reviews/P0-B.proposal-2.md`)

## Evidence

### Files Delivered (all within frozen scope)
- `scripts/verified_build.sh` (executable, `bash -n` clean)
- `phase0/float_smoke/BUILD.bazel` (exact canonical `rattle_binary` with `o3 = True, fallback = False, deps = ["@rattle//library/std"]`)
- `phase0/float_smoke/src/main.rt` (`#![targets("x86_64-linux")]`, `#![total]`, `add_bounded_f64`, `sqrt_nonneg_f64`, `main`)
- `phase0/float_smoke/specs/Lib.antt` (`err_bound = rat (1 // (2 ^ 42))`)
- `phase0/float_smoke/proofs/Lib.antt` (discharges all 7 generated proof obligations with zero axioms)

### Upstream Lemmas Used for the `2⁻⁴²` Rounding Bound and `sqrt` Finiteness
- `add_val` — `rattle/rattle/logic/floats/src/Proofs/FloatOps.antt:219-224`
- `fl_error_in_binade` — `rattle/rattle/logic/floats/src/Proofs/Rounding.antt:236-241` (applied at binade `j = 1033`, where `reach binary64 1033 = 2^12 = 4096 > 2048 ≥ |val a + val b|` and `1/2 * step binary64 1033 = 2^-42`)
- `reach` — `rattle/rattle/logic/floats/src/Proofs/Rounding.antt:58`; `step` — `rattle/rattle/logic/floats/src/Value.antt:52`
- `sqrt_val` — `rattle/rattle/logic/floats/src/Proofs/FloatOps.antt:258-271`
- `Good_in_range` — `rattle/rattle/logic/floats/src/Proofs/Patterns.antt:170-173`
- `root_nonneg`, `root_squares`, `root_to_round_near` — `rattle/rattle/logic/floats/src/Proofs/FloatOps.antt:17` (re-exported from `RattleFloats.Proofs.Sqrt`)
- `abs_le`, `of_abs_le`, `rat-add`, `rat-sub`, `rat_mono`, `rat_reflects` — `rattle/rattle/logic/floats/src/Proofs/Real.antt:44-65`

### Build, Verdict, Axioms, and Runtime Check
- Incremental verified build at 2 cores (`taskset -c 0,1 bazel --nohome_rc --nosystem_rc build --disk_cache= --remote_cache= --define checked=off --lockfile_mode=off //phase0/float_smoke:float_smoke`):
  - `INFO: Build completed successfully, 6 total actions`, elapsed `14.245s` (critical path `13.62s`).
  - `bazel-bin/phase0/float_smoke/float_smoke`: executable (`63,408` B).
  - `bazel-bin/phase0/float_smoke/float_smoke.verdict`: executable (`63,408` B).
  - `bazel-bin/phase0/float_smoke/float_smoke.verdict.axioms`: absent.
  - Axiom list: **empty (`∅`)**; no theorem introduces any axiom.
  - Runtime check (`taskset -c 0,1 bazel-bin/phase0/float_smoke/float_smoke`): exited `0`.
- Clean-cache cold rebuild at 2 cores: executed at this SHA by the implementation gate via `scripts/verified_build.sh //phase0/float_smoke:float_smoke phase0/float_smoke/float_smoke` (see `reviews/P0-B.replay-1.log`).

### Negative Test
- Temporarily dropped `Real.𝟘 Real.≤ real x` from `sqrt_nonneg_f64` in `phase0/float_smoke/src/main.rt` and replaced the two `sqrt_nonneg_f64` goals with `grind_qf` (then restored both files).
- Result: `bazel build` failed with exit code `1` in `7.376s` (`Checking the theorem of //phase0/float_smoke:float_smoke failed`), reporting counterexample `is_nan (sqrt known.args.x) = true`, `sqrt known.args.x = nan false true 0` for `sqrt_nonneg_f64-sqrt-requires` and `finite (Ieee.sqrt binary64 known.args.x) = false` for `sqrt_nonneg_f64-returns`.

### Earlier Round Notes
- Round 1 `[NOTE]` (documenting `source scripts/env.sh`) was fixed in Frozen SHA `6108f89`; Round 2 (`reviews/P0-B.proposal-2.md`) returned `VERDICT: ACCEPT` with zero findings.

## Acceptance
- **Implementation gate:** `VERDICT: ACCEPT` (`reviews/P0-B.implementation-1.md`, round 1, `codex-poli` / `gpt-6.3-astra`, reviewed SHA `0fbbb61f7316523a00110004f71e1b8a14818fe1`).
- **Clean-cache cold replay (`reviews/P0-B.replay-1.log`):** `INFO: Build completed successfully, 59 total actions`, elapsed `1445.660s` (`24m 05.66s`), critical path `1247.60s`, runtime exit `0`, zero axioms (`float_smoke.verdict.axioms` absent); free disk on `/media/rausa/4TB` = `99 GiB`.
- **Answer to implementation round-1 `[NOTE]` (`reviews/P0-B.md:31`):** Acknowledged — per `rattle/rattle/docs/REFERENCE.md:72`, Rattle excludes unproved **bodies** rather than entire modules listed under `unproved`, so definitions used by proved modules still require proof.
- **Status:** Closed (`Whole-program verified` for `//phase0/float_smoke:float_smoke`; Phase 0 remains `Planned` until item (e) passes).
