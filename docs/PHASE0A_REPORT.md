# Phase 0A — Automatic Lean-to-AnTT Translation Feasibility & Architecture Decision

**Pinned `CFD_Lean` reference:** `ae3143357c1dcd554c7ce694e6f582c64d1b3b1d` (Lean `4.36.0`, Mathlib `fc4f59e577feb1a4956671bc04ac18aaaf8cd842`, unmodified).  
**Pinned `rattle` reference:** `3237c1496bb7566637d2bacf51c67d8c984d4e56` (upstream `antt/mathlib` targets Lean `4.35.0`, Mathlib `56a005855ea17e0b0958f73ec801ae140b0a1679`, unmodified).  
**Host & limits:** Intel Core i7-9700, 62 GiB RAM, 2-core cap (`taskset -c 0,1`, `JOBS=2`), `.toolchain/` on ext4 loop image `/media/rausa/cfdrattle_tc` (SSD, `usb-storage`, `0` USB resets).

---

## 1. Executive Decision: Architecture B

By the fixed pre-measurement thresholds in `PROPOSAL.md` §5 (applied without modification via `scripts/phase0a_scalability.sh`), **all 6 criteria fall in the Pass column** (`IMPLIED_ARCHITECTURE=B`). Applying the `PROPOSAL.md` §5 selection rule between A and B — because Rattle `f64` verification contracts require native `reals.Dedekind.ℝ` interoperability (`Near` floating-point refinement, demonstrated in `0A-3` and `0A-4`) without leaking translated Lean encodings into Rattle specs — **CFD_Rattle selects Architecture B**:

- **`CFD_Lean` (`ae314335`, Lean `4.36.0`):** remains the authoritative mathematical development for exact-real finite-volume theorems.
- **Selective automatic translation (`scripts/phase0a_translate.sh` via `.toolchain/translator_copy/`):** translates only the transitive dependency closure of required theorem roots directly from unmodified `CFD_Lean` (Route (b)), with **zero patches** to `Dump.lean`, `tr`, or `TrOv.lean` and **zero unsupported declarations** across all 7 tested tiers.
- **Reusable native `reals.Dedekind.ℝ` bridge (`phase0a/bridge/`, `iso_of_bare`):** transfers translated theorems onto native AnTT `reals.Dedekind.ℝ` and `rattle_logic` once per mathematical structure.
- **Native Rattle `f64` refinement & compilation:** proves floating-point rounding bounds, memory safety, SIMD, multithreading, and `-O3` machine-code compilation natively in Rattle.

---

## 2. Route (a) vs. Route (b) Summary (`0A-2b`)

| Route | Toolchain / Mathlib | Method | Outcome | Resource Cost (2 cores, SSD) |
|---|---|---|---|---|
| **Route (a) — `over.sh`** | Lean `4.35.0` + Mathlib `56a00585` | Unmodified `rattle/antt/mathlib/tools/port/over.sh` | **FAIL** at `tables.sh:51` (`rc=2`, `roots.txt` SHA-256 `993150ad... != 0aad476f...`) | `1220s`, `6.92 GiB` peak RSS, `3.57 GiB` (`3.83 GB`) work |
| **Route (a) — selective** | Lean `4.35.0` + Mathlib `56a00585` | `scripts/phase0a_translate.sh` (`CFDLean.Burgers.Rusanov.consistent`) | **PASS** (`5,237/5,237` decls, `0` unsupported, `10,969` dual-kernel items) | `15s` check, `2.91 GiB` peak RSS |
| **Route (b) — upstream `run.sh`** | Lean `4.36.0` + Mathlib `fc4f59e5` | Unmodified `rattle/antt/mathlib/tools/run.sh` | **REJECTED** (`rc=2`, `this needs Lean 4.35.0`) | < `1s` |
| **Route (b) — selective (adopted)** | Lean `4.36.0` + Mathlib `fc4f59e5` (unmodified `CFD_Lean` `ae314335`) | `scripts/phase0a_translate.sh` (adapted `Base/{Prop,Iter,Choice}.antt` + `check.py` using `coded.Choice.eps`; **0 patches** to `Dump.lean`, `tr`, `TrOv.lean`) | **PASS** (`9,538/9,538` decls across 8 Burgers + Euler 1D roots in `0A-2b`; 7/7 tiers in `0A-5`) | `26–38s` check (`0A-2b`), `2.92 GiB` peak RSS |

---

## 3. Progressive 7-Tier Scalability Measurements (`0A-5`)

Measured by `scripts/phase0a_scalability.sh` at `taskset -c 0,1`, `JOBS=2` (initial uncached `lake build` of all 7 tier modules in the first run, log not committed: `186s`, `3.63 GiB` peak RSS; cached `lake build` in `reviews/0A-5.final-replay.log`: `3s`, `0.86 GiB` RSS; all tier numbers below are copied verbatim from `reviews/0A-5.final-replay.log`, ±`3s` across replays):

| Tier | Kind | `CFD_Lean` Module | Root Declaration | Status | Kept / Total Decls | Unsup. | Wall (`dtc`) | Peak RSS | Work Disk | Axioms (`statements/axioms.txt`) |
|---|---|---|---|---|---|---|---|---|---|---|
| 1. `burgers_1d` | Core 1D | `CFDLean.Schemes.Burgers.RusanovStability` | `CFDLean.Burgers.Rusanov.step_bounds` | **PASS** | `5,876 / 5,876` | `0` | `47s` (`14s`) | `2.92 GiB` | `0.214 GB` | `ac`, `lem`, `coded.Choice.eps` |
| 2. `euler_1d_positivity` | Core 1D | `CFDLean.Schemes.Euler.FV1DPositivity` | `CFDLean.Euler1D.step_admissible` | **PASS** | `9,452 / 9,452` | `0` | `51s` (`19s`) | `1.82 GiB` | `0.267 GB` | `ac`, `lem`, `coded.Choice.eps` |
| 3. `ssp_rk3` | Extended | `CFDLean.Schemes.Burgers.RusanovSSP` | `CFDLean.Burgers.Rusanov.ssprk3Step_iterate_stable` | **PASS** | `6,360 / 6,360` | `0` | `45s` (`13s`) | `2.92 GiB` | `0.222 GB` | `ac`, `lem`, `coded.Choice.eps` |
| 4. `hll_flux` | Extended | `CFDLean.Exec.FV.Contracts.Blocks.Extension.HLL` | `CFDLean.Exec.FV.Contracts.Blocks.burgersHLL_fluxContract` | **PASS** | `6,022 / 6,022` | `0` | `46s` (`14s`) | `3.26 GiB` | `0.215 GB` | `ac`, `lem`, `coded.Choice.eps` |
| 5. `higher_order_muscl` | Extended | `CFDLean.Schemes.Burgers.RusanovLimiters` | `CFDLean.Burgers.Rusanov.musclSsprk3Step_minmodFactor_iterate_stable` | **PASS** | `9,907 / 9,907` | `0` | `52s` (`21s`) | `2.92 GiB` | `0.271 GB` | `ac`, `lem`, `coded.Choice.eps` |
| 6. `euler_2d` | Extended | `CFDLean.Schemes.FixedMeshEuler` | `CFDLean.FixedEuler.component_balance` | **PASS** | `9,703 / 9,703` | `0` | `52s` (`19s`) | `2.31 GiB` | `0.269 GB` | `ac`, `lem`, `coded.Choice.eps` |
| 7. `binary64` | `Float` probe | `CFDLean.Exec.E1.Binary64` | `CFDLean.Exec.E1.value_isSome` | **PASS**\* | `1,721 / 1,721` | `0` | `35s` (`3s`) | `0.41 GiB` | `0.151 GB` | `ac`, `lem`, `coded.Choice.eps` |

*\*`binary64` scope:* `CFDLean.Exec.E1.Binary64.value_isSome` characterizes `Float.isFinite` only; it does not test Lean `Float` arithmetic (`+`, `*`) or rounding.  
*Per-root attribution (`antt-core --hashes --kernel proved --show`):* every single one of the 7 root theorems depends only on `"Prim.Axiom.lem"` and `"coded.Choice.eps"`; `ml.Base.Choice.eps_exists` brings in `Prim.Axiom.ac` (`reviews/0A-3.md`), and none of the 7 roots use `Prim.Axiom.ac`. All extended exact-real tiers (3–6) passed with `0` unsupported declarations and `< 10,000` declarations, so Architecture B covers both Phase 1A and the extended post-Phase-1A exact-real tiers.

---

## 4. Incremental Edit Timing, Total Disk Breakdown, and Bridge Effort

### 4.1 Incremental Edit Timing (2 cores, SSD, `reviews/0A-5.final-replay.log`)
- **`burgers_1d`:** `lean` recompile of edited `RusanovStability.lean` copy (`11s`, `3.41 GiB` RSS; leaf module for our core root — other `CFD_Lean` modules such as `RusanovSSP` import it and their rebuild is not included) + full `phase0a_translate.sh` selective translate & dual-kernel check (`47s`) + warm Bazel rebuild of `//phase0a/rattle_bridge_smoke:rattle_bridge_smoke` after unique edits to both `generated/ml/src/CFDBridge.antt` and `generated/bridge/src/Bridge.antt` (`20s`, `5 processwrapper-sandbox` actions — `cfd_logic` checks the `ml` and `bridge` sources again) = **`78s` (`1.30 min`)** (`78–79s` across replays).
  - *Caveat:* the edit test appends a comment to a scratch copy of the `.lean` file, while `phase0a_translate.sh` translates the unmodified checkout; a real proof edit can take a different time. Recompiling `phase0a/bridge/CFDBridge.lean` (`4s` in `0A-4`) and standalone `antt` bridge check (`3s` in `0A-4`) add `~7s`, giving `~85s` (`1.42 min`), still well below the `120s` (`2 min`) Pass threshold.
- **`euler_1d_positivity`:** `lean` recompile of edited `FV1DPositivity.lean` copy (`4s`, `2.18 GiB` RSS; leaf module for our core root — other `CFD_Lean` modules such as `FV1DControls` import it and their rebuild is not included) + full `phase0a_translate.sh` (`51s`) = **`55s` (`0.92 min`)** (`54–57s` across replays). *Limitation:* Euler 1D has no Rattle executable until Phase 1A, so its incremental time does not yet include a Rattle Bazel rebuild.

### 4.2 Disk Footprint Breakdown (`1 GB = 10^9 bytes`)
- **Phase 0A total (`work + cache + logic`, judged by the frozen rule):**
  - Largest tier work dir (`work_0a5_higher_order_muscl`): `0.271 GB`
  - `.toolchain/cfd_lean_route_b` (checkout + `.lake` Mathlib oleans): `8.028 GB`
  - `.toolchain/{elan,cache,lake-cache,translator_copy,tr-target}`: `6.369 + 0.916 + 0.000 + 0.001 + 0.003 = 7.289 GB`
  - `phase0a/rattle_bridge_smoke/generated` + `.toolchain/bazel-cache`: `0.012 + 9.214 = 9.226 GB`
  - **Phase 0A total = `24.81 GB` (`<= 25 GB` → Pass).** *Tight headroom:* only **`0.19 GB`** remains under the `25 GB` Pass boundary; growth of `.toolchain/bazel-cache` (`9.21 GB`) can push this total into the `25–45 GB` Arch C column.
- **Complete accounting of all excluded host / Phase-0 / prior-experiment items (`du -sb` of entire `.toolchain/` + `rattle/rattle/build`):**
  - `rattle/rattle/build`: `7.83 GB` (Phase 0 bootstrapped Rattle compiler)
  - `.toolchain/lean435_small`: `7.25 GB` (one-off `0A-1b` Lean `4.35.0` smoke project, unused by Route (b))
  - `.toolchain/cfd_lean_route_a`: `0.53 GB` (one-off `0A-2b` rejected Route (a) checkout)
  - Prior recreatable milestone work folders (`work_0a1`, `work_0a2_*`, `work_0a3*`): `4.97 GB`
  - Host toolchains & misc (`.toolchain/rustup` `0.88 GB`, `.toolchain/antt-target` `0.09 GB`, `.toolchain/bazelisk` `0.08 GB`, `.toolchain/cargo` `0.04 GB`, `.toolchain/bin` `0.01 GB`, `.toolchain/tmp` `0.01 GB`, `.toolchain/local.bazelrc`): `1.10 GB`
  - **Full host total including all excluded items = `46.49 GB` (`> 45 GB` → `Arch D` column).** Why the frozen rule does not count them: `rattle/rattle/build` and host toolchains (`8.93 GB`) are shared Phase 0 compiler infrastructure required even under Architecture D (manual porting), while `lean435_small`, `cfd_lean_route_a`, and prior `work_0a*` folders (`12.75 GB`) are one-off Phase 0A.1–0A.3 experiment artifacts not needed by the adopted Route (b) workflow (pruning those `12.75 GB` reduces even the full host total including Phase 0 compiler to `33.74 GB`).

### 4.3 Bridge Effort (`0A-3` and `0A-4`)
- **Reusable Lean `Real` ↔ AnTT `reals.Dedekind.ℝ` bridge (`0A-3`, `655` lines total):**
  - `phase0a/bridge/CFDBridge.lean`: `385` lines (`iso_of_bare` instantiation + Burgers `consistent` and `step_bounds` specializations; `4s` Lean compile).
  - `phase0a/bridge/src/{Lib,Statement,Facts,Bridge}.antt`: `3 + 40 + 120 + 107 = 270` lines (`3s` `antt` + `3s` `antt-core --kernel both` in `reviews/0A-3.md:97-98`; `3s` + `1s` in `0A-4` cold final replay, `20,421` items).
- **Rattle executable integration smoke (`0A-4`, `228` lines total):**
  - `phase0a/rattle_bridge_smoke/{src/main.rt,specs/Lib.antt,proofs/Lib.antt}`: `37 + 29 + 162 = 228` lines (`3s` warm / `1090s` cold Bazel build, `13.74 GiB` cold combined RSS).
- **Remaining per-tier bridge obligations (not yet written):**
  - **Already bridged:** `burgers_1d` (`consistent` bridged & Rattle-consumed in `0A-4`; `step_bounds` bridged to native `reals.Dedekind.ℝ` in `0A-3`).
  - **`euler_1d_positivity` (Phase 1A):** needs native `Conservative 1` / `Primitive 1` record mapping + `Real.sqrt` preservation lemma across `iso_of_bare` (the core `IsIso` order-ring isomorphism in `CFDBridge.lean` is reused directly).
  - **`ssp_rk3`, `hll_flux`, `higher_order_muscl` (Phase 1E / Phase 3):** reuse the 1D `List ℝ` / `ZMod N` periodic grid bridge from `0A-3` (`step_bounds`), adding limiter/SSP/HLL statement wrappers.
  - **`euler_2d` (Phase 2A–2B):** needs a finite-sum / `FixedMesh` cell-and-face indexing bridge.
  - **`binary64`:** not intended for bridging into Rattle `f64` proofs; `CFD_Rattle` verifies IEEE-754 `f64` refinement natively using `RattleIeee` / `Near` (Phase 1B).

---

## 5. Filled `PROPOSAL.md` §5 Phase 0A.5 Pre-Measurement Threshold Table

Thresholds are **unchanged** from `PROPOSAL.md` §5. Worst-row-wins over core 1D tiers (`burgers_1d`, `euler_1d_positivity`):

| Criterion | Measured (Core 1D Worst) | Pass (Arch A / B) | Fallback (Arch C) | Required Arch D | Result |
|---|---|---|---|---|---|
| **Closure size (per Burgers/Euler 1D target)** | `9,452` decls (`burgers=5,876`, `euler=9,452`; max extended `9,907`) | `<= 25,000` | `25,001–80,000` | `> 80,000` | **Pass** |
| **Translate + check time (at 2 threads)** | Cold: `51s` (`0.85 min`; `0A-4` cold Rattle rebuild: `18.17 min`) · Inc. edit: `78s` (`1.30 min`, `final-replay.log`; `~85s` with bridge) | `<= 30 min` cold; `<= 2 min` inc. | `30–90 min` cold; `<= 5 min` inc. | `> 90 min` cold or `> 5 min` inc. | **Pass** |
| **Peak RAM (host: 62 GiB)** | `3.63 GiB` initial uncached 7-tier `lake build` (unsaved initial run; `2.92 GiB` in `final-replay.log`; `13.74 GiB` `0A-4` cold Bazel+Rattle) | `<= 32 GiB` | `32–48 GiB` | `> 48 GiB` | **Pass** |
| **Disk footprint (Phase 0A total, `1 GB = 10^9 B`)** | `24.81 GB` (`0.19 GB` headroom; full host total with all excluded items: `46.49 GB` → Arch D) | `<= 25 GB` | `25–45 GB` | `> 45 GB` | **Pass** |
| **Unsupported declarations in target closure** | `0` (across all 7 tiers)\* | `0` | `1–10` | `> 10` or core | **Pass** |
| **Axioms in whole-program verdict** | Core tiers: `{ac, lem, coded.Choice.eps}`; `0A-4` Rattle binary: `{lem, coded.Choice.eps}` | Subset of `{lem, ac, eps}` | Same | Any disallowed | **Pass** |

*\*Note on Row 5 (hard-gate stop):* Per the frozen `0A-5` script rule, any unsupported declaration in a core tier stops `scripts/phase0a_scalability.sh` with a hard failure rather than printing an architecture vote; a hard stop is never a vote for A or B. Here all 7 tiers achieved `0` unsupported declarations.

---

## 6. Axiom & Trusted Computing Base Summary

- **Axiom policy (`PROPOSAL.md` §4.5):** Every translated tier and the `0A-4` whole-program verified Rattle executable stay strictly inside `{Prim.Axiom.ac, Prim.Axiom.lem, coded.Choice.eps}`.
- **Axiom provenance:**
  - `Prim.Axiom.lem` and `coded.Choice.eps`: introduced by translated Lean `Real` theorems (classical real analysis + Hilbert choice) and propagated into `rattle_bridge_smoke.verdict.axioms` via `bridge.Bridge.burgers_rusanov_consistent`.
  - `Prim.Axiom.ac`: `ml.Base.Choice.eps_exists` brings in `Prim.Axiom.ac` (`reviews/0A-3.md`), and none of the 7 translated roots or the `0A-4` Rattle executable verdict depend on `Prim.Axiom.ac`.
- **Cost & TCB transparency (`docs/TCB.md`, `rattle/antt/mathlib/TRUST.md`):** No published result establishes a model of AnTT with `Prim.Axiom.lem` and `Prim.Axiom.ac`; a conditional verdict proves that the executable specification follows from those axioms, not that the axioms are consistent. Purely native Rattle milestones (Phase 0 and Phase 0.5 Burgers `B-1`..`B-5`) remain `0`-axiom verdicts.
