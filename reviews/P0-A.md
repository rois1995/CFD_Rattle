# Milestone Record: P0-A (Phase 0 Scalar Smoke — Items a, c, d)

## Implementer
- Model family: Gemini (Antigravity)
- Gate reviewer family: `codex` (distinct model family per `docs/PROCESS.md` independence rule)

## Base SHA
`94d49f2` *(updated after owner-approved prompt/process commit `4620385` and `GATE-TEST` round-4 evidence `94d49f2` so the milestone diff excludes protected files and unrelated gate-test records)*

## Proposal

### Scope
Deliver Phase 0 exit items **(a)** (minimal scalar arithmetic crate), **(c)** (whole-program verified executable), and **(d)** (compiled `-O3` execution and verdict artifact check) from `PROPOSAL.md` §5, covering `phase0/scalar_smoke/{BUILD.bazel,src/main.rt,specs/Lib.antt,proofs/Lib.antt}` (updating `BUILD.bazel` to set `fallback = False`, plus any proof fixes in `phase0/scalar_smoke/proofs/` needed once verified with `rattle/rattle/build/rattle`) and the 1-line Bazel 9.3.1 compatibility fix in `scripts/env.sh` (adding `common --repo_contents_cache=` to the generated `.toolchain/local.bazelrc`, since Bazel 9.3.1 rejects a repo contents cache inside the main repo). Out of scope: floating-point (`P0-B`), SIMD/threading (`P0-E`), Phase 0A translation, `docs/STATUS.md` updates (deferred until implementation acceptance), and any edit to `rattle/`, `scripts/review.sh`, `reviews/REVIEWER_PROMPT.md`, or `docs/PROCESS.md`.

### Target `docs/BLOCKS.md` Cells
- **None** — this milestone uses the approved **Phase 0 anti-drift exception** in `docs/PROCESS.md` (*"Phase 0 and Phase 0A are the only approved exceptions"*).
- `docs/STATUS.md` target: Phase 0 stays `Planned` until all Phase 0 items (a)–(e) pass; P0-A completion will be recorded in the Phase 0 `Notes` column.

### Exact Claims and Assumptions
1. **Whole-program verified `-O3` binary without whole-build retry fallback (`phase0/scalar_smoke/BUILD.bazel`):**
   - `phase0/scalar_smoke/BUILD.bazel` must match the exact canonical `rattle_binary` definition (`o3 = True`, `fallback = False`, `deps = ["@rattle//library/std"]`, default `proved = True`, no `unproved`, no `axioms`, no `cc_deps`/`rust_deps`). Setting `fallback = False` passes `--no-fallback` (`rattle/rattle/bazel/rules.bzl:182-183`, attribute default at `:316`), so a passing verdict requires an empty whole-build retry list (`rattle/rattle/compiler/cli/rattle/src/proved.rt:159-165`). Individual functions (including in upstream stdlib) may still fall back to baseline codegen or reduced optimization (`rattle/rattle/compiler/backend/fallback/src/lib.rt:61-72`); we do not claim zero per-function fallback notes, and any notes printed by `-O3` are preserved in the replay log for inspection. *(Updated per round-8 `[NOTE]`.)*
   - **Unproved modules in upstream stdlib:** Upstream `@rattle//library/core` (`rattle/rattle/library/core/BUILD.bazel:11-16`), `@rattle//library/alloc` (`rattle/rattle/library/alloc/BUILD.bazel:11-15`), and `@rattle//library/std` (`rattle/rattle/library/std/BUILD.bazel:12-18`) declare `unproved` modules for specific unused library APIs. `phase0/scalar_smoke` declares no `unproved` modules of its own, and Rattle's whole-program verdict rejects any program that can reach an unproved module at runtime (`rattle/rattle/library/std/README.md:36`, `rattle/rattle/docs/THREAT_MODEL_DETAILS.md:36,167`); thus a passing verdict establishes that `scalar_smoke`'s runtime-reachable dependency closure contains zero unproved bodies. *(Updated per round-7 `[NOTE]`.)*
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
`3daa2850299cc5bb12229e9aac96842e3fbc811e` (`VERDICT: ACCEPT` in `reviews/P0-A.proposal-8.md`; round-8 `[NOTE]` fixed in `Proposal` §1 above)

## Evidence
- **Clean-cache verified build (2 cores, `taskset -c 0,1`, 2026-12-22):**
  - Command: `bazel --nohome_rc --nosystem_rc shutdown`, `bazel --nohome_rc --nosystem_rc clean`, `bazel --nohome_rc --nosystem_rc build --disk_cache= --remote_cache= --define checked=off --lockfile_mode=off //phase0/scalar_smoke:scalar_smoke` (all under `taskset -c 0,1`).
  - **Whole-program verdict:** `INFO: Build completed successfully, 59 total actions` (`Checking the verdict of //phase0/scalar_smoke:scalar_smoke` passed; zero warnings, zero per-function fallback notes, zero conditional-verdict headings).
  - **Artifacts:** `bazel-bin/phase0/scalar_smoke/scalar_smoke` (63,416 B, executable) and `bazel-bin/phase0/scalar_smoke/scalar_smoke.verdict` (63,416 B, executable); `scalar_smoke.verdict.axioms` absent.
  - **Axiom list:** Empty (`∅`). No axioms declared or emitted.
  - **Runtime execution:** `taskset -c 0,1 bazel-bin/phase0/scalar_smoke/scalar_smoke` exited with code `0`.
  - **Build time (cold clean at 2 cores):** `/usr/bin/time -v` wall clock `40m 49.88s` (Bazel reported `2448.379s` = `40m 48.379s`, critical path `2117.47s`, 59 actions; `@rattle//library/core:core` + `@rattle//library/std:std` theorem checks dominate; `scalar_smoke` verdict step `~33s`). *(Clarified per impl-round-3 `[NOTE]`.)*
  - **Peak RAM:** Bazel server + 2 concurrent theorem-checking actions peaked at `~17 GiB` above idle baseline (host used RAM peaked at `~35 GiB / 62 GiB` during `@rattle//library/core:core`; Bazel client max RSS `12.1 MiB`).
  - **Disk after build:** `/media/rausa/4TB` = `87 GiB` free (down from `93 GiB`, ~6 GiB cache footprint); `/` = `7.2 GiB` free; `/home` = `8.7 GiB` free.
- **Negative / adversarial verification test (executed 2026-12-22):**
  - Temporarily removed `requires { a + b < 18446744073709551616 }` from `bounded_add` in `phase0/scalar_smoke/src/main.rt` and ran `taskset -c 0,1 bazel --nohome_rc --nosystem_rc build --disk_cache= --remote_cache= --define checked=off --lockfile_mode=off //phase0/scalar_smoke:scalar_smoke`, then restored `main.rt`.
  - **Result:** Rejected with exit code `1` in `6.147s` (`5.03s` critical path): ``error: `bounded_add` has goals that its tactic doesn't prove`` on `goal overflow_add-result, line 10 : (args.a + args.b) < (2 ^ 64)` with counterexample `args.a = 18446744073709551615, args.b = 1`.
- **Round-7 `[NOTE]` resolution:** Fixed in `Proposal` §1 (added `@rattle//library/alloc` and clarified runtime-reachable exclusion per `THREAT_MODEL_DETAILS.md:167`).
- **Environment fix (`scripts/env.sh`):** Added `common --repo_contents_cache=` to the generated `.toolchain/local.bazelrc` because Bazel 9.3.1 rejects a repo contents cache inside the main repo (included in updated Proposal §Scope above).
- **Independent replay history:** `reviews/P0-A.replay-1.log` failed immediately (exit 2) due to inherited broken `BASH_FUNC_module%%` in the host shell (retained as history). `reviews/P0-A.replay-2.log` (run in clean `env -i`) passed all checks at SHA `ba3bbe4`. A fresh clean replay will run at implementation gate round 3.

## Acceptance
- **Status:** `Whole-program verified` (`scalar_smoke` accepted by independent implementation gate `reviews/P0-A.implementation-3.md` at SHA `fb6d117af907729cc7db65f6274d6c8769d1e677`, replay log `reviews/P0-A.replay-3.log`, `VERDICT: ACCEPT`, 0 axioms).
