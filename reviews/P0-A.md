# Milestone Record: P0-A (Phase 0 Scalar Smoke — Items a, c, d)

## Implementer
- Model family: Gemini (Antigravity)
- Gate reviewer family: `codex` (distinct model family per `docs/PROCESS.md` independence rule)

## Base SHA
`94d49f2` *(updated after owner-approved prompt/process commit `4620385` and `GATE-TEST` round-4 evidence `94d49f2` so the milestone diff excludes protected files and unrelated gate-test records)*

## Proposal

### Scope
Deliver Phase 0 exit items **(a)** (minimal scalar arithmetic crate), **(c)** (whole-program verified executable), and **(d)** (compiled `-O3` execution and verdict artifact check) from `PROPOSAL.md` §5, covering `phase0/scalar_smoke/{BUILD.bazel,src/main.rt,specs/Lib.antt,proofs/Lib.antt}` (updating `BUILD.bazel` to set `fallback = False`, plus any proof fixes in `phase0/scalar_smoke/proofs/` needed once verified with `rattle/rattle/build/rattle`). Out of scope: floating-point (`P0-B`), SIMD/threading (`P0-E`), Phase 0A translation, and any edit to `rattle/`, `scripts/review.sh`, `reviews/REVIEWER_PROMPT.md`, or `docs/PROCESS.md`.

### Target `docs/BLOCKS.md` Cells
- **None** — this milestone uses the approved **Phase 0 anti-drift exception** in `docs/PROCESS.md` (*"Phase 0 and Phase 0A are the only approved exceptions"*).
- `docs/STATUS.md` target: Phase 0 stays `Planned` until all Phase 0 items (a)–(e) pass; P0-A completion will be recorded in the Phase 0 `Notes` column.

### Exact Claims and Assumptions
1. **Whole-program verified `-O3` binary without whole-build retry fallback (`phase0/scalar_smoke/BUILD.bazel`):**
   - `phase0/scalar_smoke/BUILD.bazel` must match the exact canonical `rattle_binary` definition (`o3 = True`, `fallback = False`, `deps = ["@rattle//library/std"]`, default `proved = True`, no `unproved`, no `axioms`, no `cc_deps`/`rust_deps`). Setting `fallback = False` passes `--no-fallback`, so a passing verdict requires an empty whole-build retry list (`rattle/rattle/bazel/rules.bzl:316`, `rattle/rattle/compiler/cli/rattle/src/proved.rt:159-165`). Individual functions (including in upstream stdlib) may still fall back to baseline codegen or reduced optimization (`rattle/rattle/compiler/backend/fallback/src/lib.rt:61-72`); we do not claim zero per-function fallback notes, and any notes printed by `-O3` are preserved in the replay log for inspection.
   - **Unproved modules in upstream stdlib:** Upstream `@rattle//library/core` (`rattle/rattle/library/core/BUILD.bazel:11-16`) and `@rattle//library/std` (`rattle/rattle/library/std/BUILD.bazel:12-18`) declare `unproved` modules for specific unused library APIs. `phase0/scalar_smoke` declares no `unproved` modules of its own, and Rattle's whole-program verdict rejects any program that can reach an unproved module (`rattle/rattle/library/std/README.md:36`, `rattle/rattle/docs/THREAT_MODEL_DETAILS.md:36`); thus a passing verdict establishes that `scalar_smoke`'s reachable dependency closure contains zero unproved bodies.
2. **Exact contracts (`phase0/scalar_smoke/src/main.rt`, `#![targets("x86_64-linux")]`, `#![total]`):**
   - `bounded_add(a: u64, b: u64) -> u64` with `requires { a + b < 18446744073709551616 }` and `ensures { result ≡ a + b }`. The precondition is satisfiable (witness: `a = 40`, `b = 2`, `40 + 2 = 42 < 2^64`).
   - `max_u64(a: u64, b: u64) -> u64` (no precondition) with `ensures { result ≡ specs.larger a b }`, where `specs.larger : ℕ → ℕ → ℕ` in `phase0/scalar_smoke/specs/Lib.antt` returns `cond (ltb x y) y x`.
   - `main() -> u8` (no precondition) with `ensures { result ≡ 0 }`, computing `s = bounded_add(40, 2)` and `m = max_u64(s, 10)` and returning `0` iff `m == 42`.
3. **Axioms and upstream verdict behavior:**
   - Axiom set is empty (`∅`).
   - Per `rattle/rattle/bazel/rules.bzl:244-246`, `rattle/rattle/compiler/cli/rattle/src/proofs.rt:603-608`, and `rattle/rattle/compiler/cli/rattle/src/axioms.rt:16`, when a `rattle_binary` declares no `axioms`, Bazel does **not** emit a `.verdict.axioms` file, `rattle verdict` rejects any proof that uses an undeclared axiom, and conditional verdicts print `"this verdict is conditional: its proofs may use these axioms"`. The check verifies: (i) canonical `BUILD.bazel` with no `axioms`, (ii) `scalar_smoke.verdict` exists, (iii) `scalar_smoke.verdict.axioms` does not exist, and (iv) the build log does not contain the upstream conditional-verdict heading or any axiom listing.
4. **Fresh-cache clean rebuild, lockfile policy, and 2-core enforcement (`docs/TCB.md` §1.6, host resource policy):**
   - **Lockfile choice:** Use `--lockfile_mode=off` (rather than tracking `MODULE.bazel.lock`) because `MODULE.bazel` resolves `@rattle` solely via `local_path_override` to `./rattle/rattle` (pinned in `DEPENDENCIES.md`), and `--lockfile_mode=off` prevents Bazel from writing an untracked `MODULE.bazel.lock` that would violate `scripts/review.sh`'s clean-tree guard.
   - **Fresh caches without breaking 4TB isolation:** Pass `--nohome_rc --nosystem_rc` (blocking user/system rc files) and `--disk_cache= --remote_cache= --define checked=off` (disabling external disk/remote caches and Rattle's prechecked proof mode). We intentionally **never** pass `--noworkspace_rc` or `--ignore_all_rc_files`, because the workspace `.bazelrc` imports `.toolchain/local.bazelrc`, which keeps Bazel's `--output_user_root` on `/media/rausa/4TB` (93 GiB free) instead of `/home` (~9.1 GiB free).
   - **2-core enforcement:** Because `rattle/rattle/bazel/proofs.bzl:35,129` requests ≥ 12 threads inside proof actions, `bazel shutdown`, `bazel clean`, `bazel build`, and the binary execution all run under `taskset -c 0,1` so the Bazel server and every child process inherit the 2-core CPU affinity (`0,1`).
5. **Assumptions & TCB (`docs/TCB.md`):** Assumes x86-64-v3 Linux 6.18 machine model, trusted source-to-MIR frontend, AnTT kernel/elaborator, and bootstrapped `rattle/rattle/build/rattle`. Because `IsCompiledFrom` does not rule out stack/heap exhaustion aborts (`SIGTRAP`/`SIGILL`), runtime execution of the compiled binary returning exit code `0` is required to confirm progress.
6. **No numerical floors, clipping, or fallback fluxes** are introduced (and with `fallback = False`, a passing verdict requires an empty whole-build retry list; per-function backend notes are documented in item 1 above).
7. **No owner-only decisions** (`docs/PROCESS.md`) are required.

### Failure Cases
- Missing `rattle/rattle/build/rattle` causes `test -x` and `bazel build` to fail.
- Any deviation from the exact canonical `phase0/scalar_smoke/BUILD.bazel` (including comments, `proved = False`, `unproved`, `axioms`, `cc_deps`, `rust_deps`, or missing `o3 = True` / `fallback = False`) fails `diff -u`.
- Any open proof goal (e.g., removing `requires { a + b < 18446744073709551616 }` from `bounded_add`, or changing `main` to return `1` when `m == 42`) causes `bazel build //phase0/scalar_smoke:scalar_smoke` to fail.
- Missing `scalar_smoke.verdict`, presence of `scalar_smoke.verdict.axioms`, or printing the upstream conditional-verdict heading (`this verdict is conditional`) / any axiom line fails the verdict check.
- Runtime crash/abort (`SIGTRAP`/`SIGILL`) or non-zero exit status from `bazel-bin/phase0/scalar_smoke/scalar_smoke` fails the execution check.

### Check Commands
```check
test -x rattle/rattle/build/rattle
diff -u - phase0/scalar_smoke/BUILD.bazel <<'EOF'
load("@rattle//bazel:rules.bzl", "rattle_binary")

rattle_binary(
    name = "scalar_smoke",
    o3 = True,
    fallback = False,
    deps = ["@rattle//library/std"],
)
EOF
taskset -c 0,1 bazel --nohome_rc --nosystem_rc shutdown
taskset -c 0,1 bazel --nohome_rc --nosystem_rc clean
BUILD_LOG="$(mktemp)"
trap 'rm -f "$BUILD_LOG"' EXIT
taskset -c 0,1 bazel --nohome_rc --nosystem_rc build \
  --disk_cache= --remote_cache= --define checked=off --lockfile_mode=off \
  //phase0/scalar_smoke:scalar_smoke 2>&1 | tee "$BUILD_LOG"
set +e
grep -Eiq '(this verdict is conditional|may use these axioms|Prim\.Axiom\.|coded\.Choice\.|axioms?:)' "$BUILD_LOG"
ax_rc=$?
set -e
if [ "$ax_rc" -eq 0 ]; then echo "error: conditional verdict or axiom reported in build log" >&2; exit 1; elif [ "$ax_rc" -ne 1 ]; then exit "$ax_rc"; fi
test -x bazel-bin/phase0/scalar_smoke/scalar_smoke
test -x bazel-bin/phase0/scalar_smoke/scalar_smoke.verdict
test ! -e bazel-bin/phase0/scalar_smoke/scalar_smoke.verdict.axioms
taskset -c 0,1 bazel-bin/phase0/scalar_smoke/scalar_smoke
```

## Frozen SHA
*TBD (recorded upon `VERDICT: ACCEPT` of proposal gate)*

## Evidence
*TBD (recorded after `check` commands are executed)*

## Acceptance
*TBD*
