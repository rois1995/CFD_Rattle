# Milestone Record: P0-E (Phase 0 SIMD & Multithreading Smoke + `--warm` Flag — Item e)

## Implementer
- Model family: Gemini (Antigravity)
- Gate reviewer family: `codex` (distinct model family per `docs/PROCESS.md` independence rule)

## Base SHA
`5d7c512`

## Proposal

### Scope
Deliver Phase 0 exit item **(e)** (`phase0/simd_smoke` and `phase0/thread_smoke`, each compiled `-O3` with `fallback = False`, whole-program verdict, and zero axioms) from `PROPOSAL.md` §5, and add the owner-approved `--warm` option to `scripts/verified_build.sh` (per `docs/PROCESS.md` step 6). Files in scope:
- `scripts/verified_build.sh` (add optional `--warm` flag that skips `bazel shutdown` and `bazel clean` while keeping every other flag, `taskset -c 0,1`, axiom check, verdict check, and binary execution unchanged; behavior without `--warm` is unchanged).
- `phase0/simd_smoke/{BUILD.bazel,src/main.rt,specs/Lib.antt,proofs/Lib.antt}`.
- `phase0/thread_smoke/{BUILD.bazel,src/main.rt,specs/Lib.antt,proofs/Lib.antt}`.

Out of scope: Phase 0.5 Burgers, Phase 0A Lean translation, `docs/STATUS.md` updates (deferred until implementation acceptance **and** final cold replay), and any edit to `rattle/`, `scripts/review.sh`, `reviews/REVIEWER_PROMPT.md`, or `docs/PROCESS.md`.

### Target `docs/BLOCKS.md` Cells
- **None** — this milestone uses the approved **Phase 0 anti-drift exception** in `docs/PROCESS.md` (*"Phase 0 and Phase 0A are the only approved exceptions"*).
- `docs/STATUS.md` target: Phase 0 moves to `Whole-program verified` (with closing log row) only after both implementation gate `ACCEPT` **and** cold final replay (`reviews/P0-E.final-replay.log`) pass for both targets. If either target cannot obtain a clean whole-program verdict (without `cc_deps`, `rust_deps`, `axioms`, or `proved = False`), that target will be recorded as infeasible with a clean verdict in `docs/STATUS.md` (with exact error and upstream file), leaving Phase 0 open on that item.

### Exact Claims and Assumptions
1. **Optional `--warm` flag in `scripts/verified_build.sh`:**
   - Usage: `scripts/verified_build.sh [--warm] <bazel_target> <binary_relpath>`.
   - With `--warm`: skips `bazel shutdown` and `bazel clean`; runs `source scripts/env.sh`, `test -x rattle/rattle/build/rattle`, `taskset -c 0,1 bazel --nohome_rc --nosystem_rc build --disk_cache= --remote_cache= --define checked=off --lockfile_mode=off <bazel_target>`, rejects conditional verdicts or axioms in the build log, verifies `bazel-bin/<binary_relpath>` and `.verdict` exist and are executable, verifies `.verdict.axioms` is absent, and executes `taskset -c 0,1 bazel-bin/<binary_relpath>`.
   - Without `--warm`: identical to `P0-B` (runs `bazel shutdown` and `bazel clean` under `taskset -c 0,1` first).
   - Never passes `--noworkspace_rc` or `--ignore_all_rc_files`.
2. **Whole-program verified `-O3` SIMD binary (`phase0/simd_smoke/BUILD.bazel`):**
   - Exact canonical `rattle_binary(name = "simd_smoke", o3 = True, fallback = False, deps = ["@rattle//library/std"])`.
   - `phase0/simd_smoke/src/main.rt` (`#![targets("x86_64-linux")]`, `#![total]`):
     - `simd_add_f64x4(a: Simd<f64, 4>, b: Simd<f64, 4>) -> Simd<f64, 4>`:
       - Implementation computes vector addition directly via `a + b` on `Simd<f64, 4>` operands (no scalar lane decomposition or array reconstruction).
       - `requires`: all 4 lanes of `a` and `b` are finite (`IsFinite`) and `|real| ≤ 1024` (satisfiable witness: `[1.0, 2.0, 3.0, 4.0]` and `[10.0, 20.0, 30.0, 40.0]`).
       - `ensures`: for every lane `i ∈ {0, 1, 2, 3}`, lane `i` of `result` is finite (`IsFinite`) and equals the scalar IEEE-754 sum `RattleIeee.Arithmetic.add binary64 a_i b_i` (lane-by-lane equality to scalar IEEE arithmetic).
     - `main() -> u8` (`ensures { result ≡ 0 }`): builds `Simd::<f64, 4>::from_array([1.0, 2.0, 3.0, 4.0])` and `[10.0, 20.0, 30.0, 40.0]`, calls `simd_add_f64x4`, reads `to_array()`, and returns `0` iff all 4 lanes equal `[11.0, 22.0, 33.0, 44.0]`.
3. **Whole-program verified `-O3` multithreaded binary (`phase0/thread_smoke/BUILD.bazel`):**
   - Exact canonical `rattle_binary(name = "thread_smoke", o3 = True, fallback = False, deps = ["@rattle//library/std"])`.
   - `phase0/thread_smoke/src/main.rt` (`#![targets("x86_64-linux")]`):
     - `#[total] sum4(xs: &[u64; 4]) -> u64`: `requires` that the exact sum fits in `u64` (`< 2^64`), `ensures { result ≡ xs[0] + xs[1] + xs[2] + xs[3] }`.
     - `parallel_sum_pair(a: [u64; 4], b: [u64; 4]) -> u64`: computes `let (s1, s2) = std::thread::join(|| sum4(&a), || sum4(&b)); s1 + s2` so the result directly combines both threads' outputs; `requires` that the combined sum fits in `u64` (`< 2^64`; satisfiable witness: `[1, 2, 3, 4]` and `[10, 20, 30, 40]`), `total_if { 2 < this-call.lock_limit }` (matching `std::thread::join` in `rattle/rattle/library/std/src/thread.rt:56-60`), `panics_only_if { ⊥ }` (so `#[total] main` discharges both termination and panic-freedom), and `ensures { result ≡ (a[0]+a[1]+a[2]+a[3]) + (b[0]+b[1]+b[2]+b[3]) }`.
     - `#[total] main() -> u8` (`ensures { result ≡ 0 }`): discharges `2 < this-call.lock_limit` from `main`'s default lock limit, calls `parallel_sum_pair([1, 2, 3, 4], [10, 20, 30, 40])`, and returns `0` iff the combined sum equals `110`.
4. **Axioms:** Empty set (`∅`) for both targets.
5. **Assumptions & TCB (`docs/TCB.md`):** Standard Rattle TCB (x86-64-v3 Linux 6.18 with AVX2, trusted frontend, AnTT kernel/elaborator, bootstrapped `rattle/rattle/build/rattle`; stack/heap/OS thread-creation aborts not excluded by `IsCompiledFrom`, confirmed by running both binaries).
6. **No numerical floors, clipping, or fallback fluxes** are introduced.
7. **No owner-only decisions** (`docs/PROCESS.md`) are required (`--warm` in `scripts/verified_build.sh` was explicitly authorized by the owner on 2026-12-22).

### Failure Cases
- Non-canonical `BUILD.bazel` for either target fails the `diff` checks in the `check` block.
- Invoking `bazel shutdown` or `bazel clean` when `--warm` is passed fails the `bash -x` trace check in the `check` block.
- Dropping lane finiteness or boundedness from `simd_add_f64x4`, or mismatching any lane index, fails AnTT verification (negative test to be run and recorded in Evidence).
- Returning only one partial sum (e.g., `s1` instead of `s1 + s2`) in `parallel_sum_pair` fails `ensures` verification; dropping the combined overflow precondition fails a safety or callee-precondition obligation before `ensures`.
- Any axiom emitted in the build log, presence of `.verdict.axioms`, missing `.verdict`, or non-zero exit of either binary fails `scripts/verified_build.sh`.

### Check Commands
```check
bash -n scripts/verified_build.sh
test -x scripts/verified_build.sh
diff -u - phase0/simd_smoke/BUILD.bazel <<'EOF'
load("@rattle//bazel:rules.bzl", "rattle_binary")

rattle_binary(
    name = "simd_smoke",
    o3 = True,
    fallback = False,
    deps = ["@rattle//library/std"],
)
EOF
diff -u - phase0/thread_smoke/BUILD.bazel <<'EOF'
load("@rattle//bazel:rules.bzl", "rattle_binary")

rattle_binary(
    name = "thread_smoke",
    o3 = True,
    fallback = False,
    deps = ["@rattle//library/std"],
)
EOF
tlog="$(mktemp)"; trap 'rm -f "$tlog"' EXIT
bash -x scripts/verified_build.sh --warm //phase0/simd_smoke:simd_smoke phase0/simd_smoke/simd_smoke 2>"$tlog"
set +e; grep -Eq 'bazel.*\b(shutdown|clean)\b' "$tlog"; rc=$?; set -e; test "$rc" -eq 1
scripts/verified_build.sh --warm //phase0/thread_smoke:thread_smoke phase0/thread_smoke/thread_smoke
```

## Frozen SHA
`780e22db6559fc5ab4239c9b1bcf6c99fbd86a99` (accepted by `reviews/P0-E.proposal-3.md`)

## Evidence

### Files Delivered (all within frozen scope)
- `scripts/verified_build.sh` (added optional `--warm` flag skipping `bazel shutdown` and `bazel clean` while keeping every other flag, `taskset -c 0,1`, axiom check, verdict check, and binary execution unchanged; behavior without `--warm` unchanged)
- `phase0/simd_smoke/{BUILD.bazel,src/main.rt,specs/Lib.antt,proofs/Lib.antt}` (`o3 = True, fallback = False`, `a + b` on `Simd<f64, 4>`, lane-by-lane equality to `Ieee.add binary64` and finiteness)
- `phase0/thread_smoke/{BUILD.bazel,src/main.rt,specs/Lib.antt,proofs/Lib.antt}` (`o3 = True, fallback = False`, `std::thread::join` two-thread fork-join with `total_if { 2 < this-call.lock_limit }` and `panics_only_if { ⊥ }`, `main` `#[total]` with `ensures { result ≡ 0 }`)

### Warm Verified Builds, Verdicts, Axioms, and Runtime Checks (2 cores, `taskset -c 0,1`)
- `//phase0/simd_smoke:simd_smoke`:
  - `scripts/verified_build.sh --warm //phase0/simd_smoke:simd_smoke phase0/simd_smoke/simd_smoke`
  - `INFO: Build completed successfully, 6 total actions`, elapsed `25.106s` (critical path `23.06s`).
  - `bazel-bin/phase0/simd_smoke/simd_smoke` (`63,408` B) and `simd_smoke.verdict` (`63,408` B) both executable and byte-identical; `simd_smoke.verdict.axioms` absent; runtime exit `0`.
  - Axiom list: **empty (`∅`)**.
- `//phase0/thread_smoke:thread_smoke`:
  - `scripts/verified_build.sh --warm //phase0/thread_smoke:thread_smoke phase0/thread_smoke/thread_smoke`
  - `INFO: Build completed successfully, 7 total actions`, elapsed `69.134s` (critical path `43.56s`).
  - `bazel-bin/phase0/thread_smoke/thread_smoke` (`118,904` B) and `thread_smoke.verdict` (`118,904` B) both executable and byte-identical; `thread_smoke.verdict.axioms` absent; runtime exit `0`.
  - Axiom list: **empty (`∅`)**.
- Final cold clean replay without `--warm` (with 10s RSS sampling of `bazel` + `rattle` processes) will be executed and saved to `reviews/P0-E.final-replay.log` immediately upon implementation gate `ACCEPT` per `docs/PROCESS.md` step 6.

### Negative Tests
- **`thread_smoke`:** Temporarily changed `s1 + s2` to `s1` in `parallel_sum_pair` (then restored). `bazel build` failed with exit code `1` in `19.251s` with counterexample `a = [0, 0, 0, 0], b = [1, 0, 0, 0], s1 = 0, s2 = 1`.
- **`simd_smoke` (controlled negative test):** With `phase0/simd_smoke/src/main.rt` and `phase0/simd_smoke/proofs/Lib.antt` completely unchanged (identical proof strategy to the passing control), temporarily mismatched the lane index in `phase0/simd_smoke/specs/Lib.antt` (`lane b 0` instead of `lane b i` in `LaneWiseAdd4`, then restored). `bazel build` failed with exit code `1` in `10.011s` directly on `simd_add_f64x4-returns` (`expected lane known.add.result i ≡ Ieee.add binary64 (lane known.args.a i) (lane known.args.b 0), found ... (lane known.args.b i)`).

### Answer to Earlier Round Notes
- Proposal round-3 `[NOTE]` (`reviews/P0-E.md:45`): Acknowledged — executing both binaries confirms successful completion of those concrete runs; resource-exhaustion (stack/heap/OS thread-creation) abort limitations follow from `IsCompiledFrom` and `docs/TCB.md`.

## Acceptance
- **Implementation gate:** `VERDICT: ACCEPT` (`reviews/P0-E.implementation-2.md`, round 2, `codex-poli` / `gpt-6.3-astra`, reviewed SHA `1aa61ba00c75c334d16b828a0f696551c574c36e`, zero findings).
- **Final cold replay (`reviews/P0-E.final-replay.log`, without `--warm`, 2 cores):**
  - `//phase0/simd_smoke:simd_smoke`: `INFO: Build completed successfully, 59 total actions`, elapsed `1924.559s` (`32m 04.56s`), critical path `1567.76s`, zero axioms, runtime exit `0`.
  - `//phase0/thread_smoke:thread_smoke`: `INFO: Build completed successfully, 59 total actions`, elapsed `1820.706s` (`30m 20.71s`), critical path `1647.12s`, zero axioms, runtime exit `0`.
  - **Peak combined `bazel`+`rattle` RSS (10s sampling):** `15,197,812 KiB` (`14.49 GiB`).
  - **Free disk after final replay:** `/media/rausa/4TB` = `101 GiB` (`/` = `7.3 GiB`, `/home` = `6.0 GiB`).
- **Status:** Closed (`Whole-program verified` for both `simd_smoke` and `thread_smoke`; all Phase 0 items (a)–(e) now pass).
