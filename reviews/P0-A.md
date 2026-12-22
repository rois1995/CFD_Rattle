# Milestone Record: P0-A (Phase 0 Scalar Smoke — Items a, c, d)

## Implementer
- Model family: Gemini (Antigravity)
- Gate reviewer family: `codex` (distinct model family per `docs/PROCESS.md` independence rule)

## Base SHA
`1b8d21f`

## Proposal

### Scope
Deliver Phase 0 exit items **(a)** (minimal scalar arithmetic crate), **(c)** (whole-program verified executable), and **(d)** (compiled `-O3` execution and verdict artifact check) from `PROPOSAL.md` §5, covering `phase0/scalar_smoke/{BUILD.bazel,src/main.rt,specs/Lib.antt,proofs/Lib.antt}` (plus proof fixes in `phase0/scalar_smoke/proofs/` if needed once `rattle/rattle/build/rattle` exists). Out of scope: floating-point (`P0-B`), SIMD/threading (`P0-E`), Phase 0A translation, and any edit to `rattle/`, `scripts/review.sh`, `reviews/REVIEWER_PROMPT.md`, or `docs/PROCESS.md`.

### Target `docs/BLOCKS.md` Cells
- **None** — this milestone uses the approved **Phase 0 anti-drift exception** in `docs/PROCESS.md` (*"Phase 0 and Phase 0A are the only approved exceptions"*).
- `docs/STATUS.md` target: Phase 0 stays `Planned` until all Phase 0 items (a)–(e) pass; P0-A completion will be recorded in the Phase 0 `Notes` column.

### Exact Claims and Assumptions
1. **Whole-program verified `-O3` binary (`phase0/scalar_smoke/BUILD.bazel`):**
   - `rattle_binary(name = "scalar_smoke", o3 = True, deps = ["@rattle//library/std"])` with default `proved = True`, no `unproved` modules, no foreign `cc_deps`/`rust_deps`, and no `axioms`.
2. **Exact contracts (`phase0/scalar_smoke/src/main.rt`, `#![targets("x86_64-linux")]`, `#![total]`):**
   - `bounded_add(a: u64, b: u64) -> u64` with `requires { a + b < 18446744073709551616 }` and `ensures { result ≡ a + b }`. The precondition is satisfiable (witness: `a = 40`, `b = 2`, `40 + 2 = 42 < 2^64`).
   - `max_u64(a: u64, b: u64) -> u64` (no precondition) with `ensures { result ≡ specs.larger a b }`, where `specs.larger : ℕ → ℕ → ℕ` in `phase0/scalar_smoke/specs/Lib.antt` returns `cond (ltb x y) y x`.
   - `main() -> u8` (no precondition) with `ensures { result ≡ 0 }`, computing `s = bounded_add(40, 2)` and `m = max_u64(s, 10)` and returning `0` iff `m == 42`.
3. **Axioms:** Empty set (`∅`). No axioms may be declared or emitted by the verdict.
4. **Assumptions & TCB (`docs/TCB.md`):** Assumes x86-64-v3 Linux 6.18 machine model, trusted source-to-MIR frontend, AnTT kernel/elaborator, and bootstrapped `rattle/rattle/build/rattle`. Because `IsCompiledFrom` does not rule out stack/heap exhaustion aborts (`SIGTRAP`/`SIGILL`), runtime execution of the compiled binary returning exit code `0` is required to confirm progress.
5. **No floors, clipping, or fallbacks** are introduced.
6. **No owner-only decisions** (`docs/PROCESS.md`) are required.

### Failure Cases
- Missing `rattle/rattle/build/rattle` causes `test -x` and `bazel build` to fail.
- Any open proof goal (e.g., removing `requires { a + b < 18446744073709551616 }` from `bounded_add`, or changing `main` to return `1` when `m == 42`) causes `bazel build //phase0/scalar_smoke:scalar_smoke` to fail.
- Introducing `proved = False`, `unproved`, `axioms`, `cc_deps`, or `rust_deps` in `phase0/scalar_smoke/BUILD.bazel` fails the `BUILD.bazel` guard.
- Missing `scalar_smoke.verdict` (from `prove_and_compile` in `rattle/rattle/bazel/proofs.bzl`) or a non-empty `scalar_smoke.verdict.axioms` fails the verdict check.
- Runtime crash/abort (`SIGTRAP`/`SIGILL`) or non-zero exit status from `bazel-bin/phase0/scalar_smoke/scalar_smoke` fails the execution check.

### Check Commands
```check
test -x rattle/rattle/build/rattle
! grep -Eq 'proved[[:space:]]*=[[:space:]]*False|unproved[[:space:]]*=|axioms[[:space:]]*=|cc_deps[[:space:]]*=|rust_deps[[:space:]]*=' phase0/scalar_smoke/BUILD.bazel
grep -Eq 'o3[[:space:]]*=[[:space:]]*True' phase0/scalar_smoke/BUILD.bazel
bazel build //phase0/scalar_smoke:scalar_smoke
test -x bazel-bin/phase0/scalar_smoke/scalar_smoke
test -x bazel-bin/phase0/scalar_smoke/scalar_smoke.verdict
test ! -s bazel-bin/phase0/scalar_smoke/scalar_smoke.verdict.axioms
bazel-bin/phase0/scalar_smoke/scalar_smoke
```

## Frozen SHA
*TBD (recorded upon `VERDICT: ACCEPT` of proposal gate)*

## Evidence
*TBD (recorded after `rattle/rattle/build/rattle` finishes bootstrapping and `check` commands are executed)*

## Acceptance
*TBD*
