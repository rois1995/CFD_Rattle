# Trusted Computing Base (TCB) and Threat Model

This document summarizes the trusted computing base and assumptions for `CFD_Rattle`, verified directly against the pinned `anthropics/rattle` revision `3237c1496bb7566637d2bacf51c67d8c984d4e56` (`rattle/rattle/docs/THREAT_MODEL.md`, `THREAT_MODEL_DETAILS.md`, `rattle/compiler/backend/refinement/README.md`, and `rattle/antt/README.md`).

## 1. What Is Trusted

1. **Rattle Front End (Source → MIR)**: Not formally verified. Rattle's source language has no formal semantics; proofs are about MIR. Known bugs exist in the front end (e.g., method resolution or misleading contract patterns), which can cause the verified MIR to differ from the author's reading of the `.rt` source.
2. **MIR Semantics & Program Logic Definitions**: The formal semantics of MIR, the program logic, standard library contracts (`core`, `alloc`, `heap`, `global`, `std`), and the statement of `IsCompiledFrom` / `IsBuiltFrom` are trusted.
3. **AnTT Proof Checker (Kernel & Elaborator)**: AnTT's fast Rust kernel, elaborator, serializer, and cache are new and not line-by-line audited. (AnTT also ships a slow kernel `antt-core` for independent rechecking with fresh caches.)
4. **Bootstrapped `rattle` Executable**: While the backend's source is verified against MIR, the `rattle` binary built by `bootstrap.sh` statically links AnTT and musl without a whole-program verdict, so the bootstrap process and host Rust/musl toolchains are trusted.
5. **x86-64 & Linux 6.18 Machine Model**: Tested (via Lean executable model) but not proven to match real Intel/AMD silicon or Linux kernels. Assumes x86-64-v3 (AVX2) processor (and Intel NaN selection for FMA/AVX-512 on AMD), no hardware/kernel bugs, no debugger/uprobe, no `/proc/self/mem` tampering, FDs 0/1/2 open, and no blocking seccomp filter on runtime syscalls.
6. **Build System & Caches**: Bazel, build rules, SHA-256, and AnTT/Bazel caches. **Cache soundness hole:** stale AnTT caches have previously accepted false statements when axioms/files changed; clean rebuilds with fresh caches are mandatory for milestone acceptance.
7. **External Axioms (Project Axiom Policy — User Decision, 2026-12-22; Updated 2026-12-23):**
   - In Rattle executable verdicts (and `--over` checks), a milestone verdict in `CFD_Rattle` may list **only**: `Prim.Axiom.lem`, `Prim.Axiom.ac`, and `coded.Choice.eps`.
   - In isolated upstream translation checks (`run.sh` without `--over`), the choice axiom appears under the name `ml.Base.Choice.eps`. It is the same axiom as `coded.Choice.eps` (`rattle/antt/mathlib/tools/check.py:38-40`) and is permitted **only** in those standalone translation checks.
   - **Any other axiom fails the milestone acceptance gate** (`PROPOSAL.md` Section 6.3).
   - Every milestone record must name every axiom that its verdict lists and identify which theorem(s) bring it in.
   - **Consistency cost:** No published result gives a model of AnTT with `lem` and `ac` (source: `rattle/antt/mathlib/TRUST.md`). A verdict shows that the theorem follows from the axioms under AnTT's rules; it does **not** show that the axioms are consistent.
   - **Propagation of `eps`:** Translated proofs with `sqrt`, limits, or infinite sums carry `coded.Choice.eps`. Every whole-program verdict prints all declared axioms and must be inspected.

## 2. What a Whole-Program Verified Build Guarantees (and Does NOT Guarantee)

Assuming the TCB above is sound and there is **no foreign code (FFI)**:
- **Guaranteed:**
  - No MIR undefined behavior for any input or thread schedule.
  - `main`'s contract holds if `main` returns (and `always io` holds on completed syscalls).
  - Panic-freedom if `#[never_panics]` / `#[total]` is proved.
  - Termination if `main` is `#[total]`, no thread is starved, and Linux answers runtime calls (note: total code cannot perform blocking I/O).
- **NOT Guaranteed:**
  - **Resource-exhaustion abort-freedom**: Any verified program may abort on stack overflow (`SIGTRAP`), heap OOM (`SIGILL`), thread exhaustion, or generic type depth/size limits. Notably, `IsCompiledFrom` allows a stack overflow at *any* call, so a binary must actually be executed to confirm progress.
  - **Library builds alone**: A passing `rattle_library` build does not constitute whole-program verification. Only a verified `rattle_binary` verdict (without `proved = False` or `unproved` modules) invokes the end-to-end backend theorem.
  - **PDE convergence / physical truth**: Compilation refinement (`IsCompiledFrom`) only preserves the MIR contract; mathematical validity of the PDE/FV specification must be proved separately in AnTT.

## 3. Composition of Verification Claims in CFD_Rattle

For each executable milestone, the end-to-end chain composes three distinct links:
1. **AnTT Mathematical / Numerical Proof (`specs/` + `proofs/`)**: Proves properties of the exact-real FV scheme and (from Phase 1B onward) quantitative floating-point refinement (`May ℝ` / `Near`) of the MIR operations.
2. **Rattle Contract Verification (`rattle_binary`)**: Discharges memory safety, index bounds, arithmetic domain obligations, and functional `requires`/`ensures` on MIR, producing a whole-program verdict and axiom list.
3. **Verified Backend Compilation (`IsCompiledFrom`)**: Carries the MIR guarantee down to the compiled x86-64 Linux executable (including `o3 = True`, `whole_program = True`).
