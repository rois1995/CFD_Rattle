# CFD_Rattle — Milestone & Verification Status

## Status Taxonomy
`Planned` · `Implemented` · `Numerically tested` · `Formally specified` · `Partially proved` · `Fully proved under documented assumptions` · `Whole-program verified` · `Independently replayed`

## Milestone Tracker

| Milestone | Scope | Current Status | Notes / Artifacts |
|---|---|---|---|
| **Phase 0** | Toolchain bootstrap (4TB), external Bazel workspace, scalar + `f64` + whole-program + SIMD/thread smoke tests | `Whole-program verified` | Bootstrap complete (`build/rattle` 107 MB); all items (a)–(e) **ACCEPTED** & cold-replayed with zero axioms: `P0-A` (`scalar_smoke`), `P0-B` (`float_smoke`), `P0-E` (`simd_smoke` + `thread_smoke`, `reviews/P0-E.implementation-2.md`, `reviews/P0-E.final-replay.log`, peak RSS `14.49 GiB`, `101 GiB` free on 4TB). |
| **Phase 0.5** | Verified Burgers 1D periodic Rusanov + Forward Euler (`f64` scalar) | `Whole-program verified` | `B-1` (flux model & consistency), `B-2` (periodic uniform 1D `N=8, K=4` step + whole-program `-O3` executable), `B-3` (exact-real periodic conservation, interface pairing, & constant-state preservation), `B-4` (quantitative `f64` rounding bounds & FP conservation defect), and `B-5` (exact-real incremental form, CFL `1/2`, & discrete maximum principle `step_bounds`) **ACCEPTED** & cold-replayed (all 0 axioms). **Executable & proof limits:** `N = 8` and `K = 4` are hardcoded (no loops, no external input); the discrete maximum principle is proved only over exact reals (no `f64` proof that states remain bounded across arbitrary steps). Open exact-real items (deferred): classical flux monotonicity (`eval_mono_left`/`eval_anti_right`) and TVD (`step_totalVariation_le`). Next: Phase 0A (`0A-1`–`0A-5`). |
| **Phase 0A** | Automatic Lean-to-AnTT translation (`antt/mathlib` pipeline, Lean 4.35/4.36 compat, `CFD_Lean` minimal slice, native `ℝ` bridge, Rattle integration, scalability) | `Whole-program verified` | **COMPLETE.** `0A-1b`, `0A-1c` (SSD loop image), `0A-2b` (Route (a) `over.sh` failed at `tables.sh:51`; Route (b) selective translation on unmodified `CFD_Lean` `ae314335` Lean `4.36.0` passed `9,538/9,538` decls), `0A-3` (`iso_of_bare` native `reals.Dedekind.ℝ` bridge), `0A-4` (whole-program `-O3` Rattle executable `rattle_bridge_smoke` consuming bridged `CFDLean.Burgers.Rusanov.consistent`, axioms `lem` + `coded.Choice.eps`, cold final replay `1090s`, `13.74 GiB` RSS), and `0A-5` (7/7 scalability tiers passing with `0` unsupported decls, filled `PROPOSAL.md` §5 table, **Architecture B** selected in `docs/PHASE0A_REPORT.md`) all **ACCEPTED** & replayed (`USB_RESETS=0`). Next: Phase 1A (Euler 1D under Architecture B). |
| **Phase 1A** | Scalar Compressible Euler 1D (Rusanov + FE, periodic uniform) | `Whole-program verified` | **COMPLETE** ([`PHASE1A_REPORT.md`](PHASE1A_REPORT.md): what is proved, what is only tested, what is open). `E1-R1` (Risk 1: verified 80-cell periodic `[f64; 80]` array loop, no manual unrolling, `-O3`, `∅` axioms, cold final replay `1034s`, `14.86 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed; `E1-R2` (Risk 2: verified `f64` sound-speed kernel `sqrt(gamma * p / rho)` with explicit domain, exact-real definition + one witness value, `-O3`, `∅` axioms, cold final replay `3081s`, `13.82 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed; `E1-R3` (Risk 3: three `CFD_Lean` 1D Euler theorems bridged to native `ℝ`, among them `step_admissible`; axioms `lem`, `eps` per theorem, `USB_RESETS=0`) **ACCEPTED** & replayed; `E1-1` (state test, pressure and primitive values in `f64`; exact-real conserved values from primitive values, `-O3`, `∅` axioms, cold final replay `1251s`, `13.53 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed; `E1-2` (momentum flux, energy flux and wave speed in `f64`; exact-real flux definitions and speed bound, `-O3`, `∅` axioms, cold final replay `1331s`, `13.60 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed; `E1-3` (three-component Rusanov face in `f64`, consistency in exact reals, `-O3`, `∅` axioms, cold final replay `1330s`, `13.93 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed; `E1-4` (periodic step on 80 cells in `f64`; conservation and constant states in exact reals, `-O3`, `∅` axioms, cold final replay `1376s`, `13.11 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed; `E1-5` (positivity of density and pressure for one step if `lam * s ≤ 1`, exact reals; axioms `lem`, `eps`, `USB_RESETS=0`) **ACCEPTED** & replayed; `E1-6` (whole program for `cases/euler-density-wave.json`: exit code `0` implies the 95-step run stayed in the domain and ended on the reference table, `-O3`, `∅` axioms, cold final replay `1181s`, `13.26 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed; next: Phase 1B (plan below). Target parity case: `CFD_Lean` `cases/euler-density-wave.json`. |
| **Phase 1B** | Quantitative FP refinement (`May ℝ` / `Near`) | `Partially proved` | **All milestones `F1-1` to `F1-8` closed; report: [`PHASE1B_REPORT.md`](PHASE1B_REPORT.md).** The status stays `Partially proved`: no bound on the distance from the exact run over many steps, one case only. Absolute error bounds for the `f64` formulas of Phase 1A (plan below); `F1-1` (pressure within `2^-28` of the exact pressure on the state box, `-O3`, `∅` axioms, cold final replay `874s`, `13.74 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed; `F1-2` (velocity within `2^-44`, momentum flux `2^-35`, energy flux `2^-26`, and pressure `2^-36`, on the domain, `-O3`, `∅` axioms, cold final replay `1077s`, `13.66 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed; `F1-3` (sound speed within `2^-25` and wave speed `|u| + c` within `2^-24`, on the domain, `-O3`, `∅` axioms, cold final replay `1302s`, `13.40 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed; `F1-4` (Rusanov face within `2^-20` for the mass, `2^-17` for the momentum and `2^-14` for the energy, on the domain, `-O3`, `∅` axioms, cold final replay `1256s`, `13.16 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed; `F1-5` (one step on 80 cells, `gamma = 2`: each new cell within `lam 2^-19 + 2^-35` for the density, `lam 2^-16 + 2^-32` for the momentum and `lam 2^-13 + 2^-29` for the energy of the exact step from the same cells, `-O3`, `∅` axioms, cold final replay `859s`, `13.47 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed; `F1-6` (totals over 80 cells in one `f64` step, `gamma = 2`: density moves by at most `2^-40`, momentum `2^-36`, energy `2^-31`, `-O3`, `∅` axioms, cold final replay `1062s`, `13.30 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed; `F1-7` (one step, `gamma = 2`, 80 cells: `lam s ≤ 1/2` after all roundings, and positive density and exact pressure if the exact step has a margin; that it has the margin is not proved, `-O3`, `∅` axioms, cold final replay `1307s`, `12.96 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed; `F1-8` (totals after any number `N` of steps of the reference case, if the domain check passes before each one: at most `N` times the bounds of `F1-6`, `-O3`, `∅` axioms, cold final replay `854s`, `13.71 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. |
| **Phase 1S** | Block structure: one generic solver skeleton, with fluxes, models and execution modes that plug in | `Partially proved` | **All milestones closed; report: [`PHASE1S_REPORT.md`](PHASE1S_REPORT.md).** The status stays `Partially proved`: mesh, boundary, reconstruction and time method are not interfaces, and the solver does not use lanes yet. Owner decision 2026-12-25 (plan and full text below). `S1-1` (interface of flux and model, cost of the trait `+0.8%`, `-O3`, `∅` axioms, cold final replay `871s`, `12.67 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `S1-R2` (one proved loop for any number of cells known at compile time; run-time number not tried, `-O3`, `∅` axioms, cold final replay `857s`, `13.31 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `S1-2` (generic periodic step and time loop; conservation of the totals and constant state proved once in real numbers, `-O3`, `∅` axioms, cold final replay `871s`, `13.50 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `S1-3` (Euler on the generic solver: the final contract of `E1-6`, the same 240 numbers, time ratio `1.01` in the replay, limit `1.10`, `-O3`, `∅` axioms, cold final replay `1046s`, `13.38 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `S1-4` (Burgers on the same generic step: contracts and proved results of `B-2`; time ratio `0.98`, limit `1.10`, `-O3`, `∅` axioms, cold final replay `933s`, `13.21 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `S1-5` (The rounding bounds of Phase 1B hold on the skeleton; with `run_gas` also for a free number of cells, `gamma`, `dx`, end time and a CFL number up to 0.4, `-O3`, `∅` axioms, cold final replay `869s`, `13.01 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `S1-6` (A third flux costs 36 lines of code and 115 lines of proof, with no change of the skeleton, `-O3`, `∅` axioms, cold final replay `873s`, `13.30 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `S1-R3` (One kernel for 1 number and for 4 lanes, each lane equal to the scalar result; no gain in time measured (ratio `0.99`), because the compiler already uses 4 lanes, `-O3`, `∅` axioms, cold final replay `1389s`, `10.85 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. Next: the owner picks the next phase. |
| **Phase 1E** | Physics on the skeleton: reconstruction, time method, boundary and mesh as real interfaces, HLL, run-time number of cells, positivity, rounding bounds in the interface | `Partially proved` | Owner decision 2026-12-25, evening (plan and full text below). It comes before Phase 1C. `P1-R1` (number of cells chosen at run time: `blocks1d/cells` on slices, time `0.94` of the version with a constant `N`, `-O3`, `∅` axioms, cold final replay `893s`, `13.58 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `P1-1` (joins `P1-2`, `P1-4`, `P1-5`: reconstruction, time method, boundary and mesh as traits with two or more instances each in `blocks1d/scheme`; 8 reference cases of `CFD_Lean` bit by bit at the last step; time `0.94` (Euler) and `1.03` (Burgers) of the Phase 1S programs, `-O3`, `∅` axioms, cold final replay `1389s`, `11.64 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `P1-3` (HLL flux for every model with the trait `Signals`, with two cases, Burgers and the ideal gas with any `gamma`; no change of the skeleton; the reference case `hll-burgers-line` of `CFD_Lean` bit by bit at the last step, `-O3`, `∅` axioms, cold final replay `1247s`, `10.99 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `P1-6` (positive density and pressure in `f64` for Rusanov with forward Euler, first order: a stricter test before each step, `step_positive` and `run_positive` in `blocks1d/positive`; no bridge to `CFD_Lean`, `-O3`, `∅` axioms, cold final replay `1282s`, `13.46 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `P1-7` (rounding bounds in the interface: the optional laws `NearModel` and `NearFlux`, Rusanov once for every model with the law, the bounds of the step and of the totals once for every flux with the law, in `blocks1d/bounds`; cases Burgers and `Gas`; HLL is open work, `-O3`, `∅` axioms, cold final replay `888s`, `13.49 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `P1-8` (whole programs that combine the new parts, each with a contract on exit code `0`: `whole_burgers` (four reference cases of `CFD_Lean`), `whole_square` (`burgers-square-wave`), `whole_gas` (HLL, MUSCL with minmod, outflow, SSP-RK2); all closed `S1-*` and `P1-*` checks pass again; MUSCL without a limiter was added under owner rule d, only for the four reference cases that need it, and it is not named in `PROPOSAL.md`; Phase 1E is complete, report: `docs/PHASE1E_REPORT.md`, `-O3`, `∅` axioms, cold final replay `908s`, `12.12 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. |
| **Phase 1C** | Verified AVX2 SIMD (`Simd<f64, 4>`) inside the solver | `Partially proved` | **All milestones closed; report: [`PHASE1C_REPORT.md`](PHASE1C_REPORT.md).** The status stays `Partially proved`: that a run is `ok` is not proved, the update of the cells and the stages are scalar code, and with 27 cells the lanes are slower. After Phase 1E, with no stop between them; milestones `V1-*` below. `V1-2` (with `V1-1` and `V1-3`: the face loop and the cell test of the solver with `W` lanes, each lane equal to the scalar IEEE result; Burgers with Rusanov, first order, `-O3`, `∅` axioms, cold final replay `1501s`, `12.86 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `V1-4` (division and square root with lanes, the gas with Rusanov, first order; the case of `E1-6` on 4 lanes with the same final contract, `-O3`, `∅` axioms, cold final replay `994s`, `9.39 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `V1-5` (the pieces of Phase 1E with lanes: HLL with selections, MUSCL with minmod and without a limiter; SSP-RK, outflow, cells of different widths and any number of cells with no or few new proofs, `-O3`, `∅` axioms, cold final replay `1058s`, `9.39 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `V1-6` (the programs of `P1-8` on 4 lanes with the same contracts, and the table of times: gain with 200 cells, slower with 27 cells, `-O3`, `∅` axioms, cold final replay `2276s`, `12.10 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. The owner chose the next phases on 2026-12-27: Phase 1R, then Phase 2A. |
| **Phase 1R** | Reorder: one solver in a new folder, with the safe set `K` in the interface and one invariant-domain theorem for every combination | `Partially proved` | **All milestones closed; report: [`PHASE1R_REPORT.md`](PHASE1R_REPORT.md).** The status stays `Partially proved`: rounding is proved only for one step of first order with Rusanov and forward Euler, and that a run passes its tests is not proved. Owner decision 2026-12-27 (plan and full text below). It comes before Phase 2A. Milestones `R1-*`. `R1-1` (with `R1-0`, the design in [`DESIGN_1R.md`](DESIGN_1R.md): the safe set `K` in the interface of the model, the law of `FluxContract` for Rusanov once for every model, Burgers and the gas in one dimension, `-O3`, `∅` axioms, cold final replay `960s`, `14.25 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `R1-2` (the mesh of cells and faces with oriented areas (ring and open line, equal or different widths, number of cells at run time), the boundary, first-order states at the faces, and the one solver for `W` lanes, with the same bits as `blocks1d/scheme` in the tested cases, `-O3`, `∅` axioms, cold final replay `946s`, `13.31 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `R1-3` (the theorem once for every flux, mesh, boundary and time method: an exact step stays in `K` under the CFL condition, the totals change only through the boundary, and a constant state stays, `-O3`, `∅` axioms, cold final replay `992s`, `14.00 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `R1-4` (from exact to `f64` once for every flux with `NearFlux`: on the new solver, a run-time test gives the landing in the goal set, the distance from the exact step and the bound of the totals, `-O3`, `∅` axioms, cold final replay `1521s`, `13.74 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `R1-5` (HLL and MUSCL with minmod in the same scheme, written once for every model and mesh; one Euler step in exact numbers keeps the cells in `K` with both; same bits as `blocks1d/scheme` for Burgers and the gas, `-O3`, `∅` axioms, cold final replay `1190s`, `10.10 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `R1-6` (the scalar code and the code with lanes are one text; two steps with different numbers of lanes give equal numbers (a theorem, for every flux and mesh); positivity and bounds hold with lanes without a new proof, `-O3`, `∅` axioms, cold final replay `1229s`, `14.35 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `R1-7` (the cases of `E1-6` and `P1-8` on the one solver, with the same numbers; one time loop; for code `0` every state is in `K`, by a test at run time; times measured, `-O3`, `∅` axioms, cold final replay `1524s`, `13.85 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. All checks `S1-*`, `P1-*`, `V1-*` passed again on commit `a1dff38`. The exit rule does not apply: `R1-3` and `R1-4` are closed. |
| **Phase 2A** | Cartesian Euler 2D, as a new mesh and a new model on the solver of Phase 1R | `Partially proved` | **All milestones closed; report: [`PHASE2A_REPORT.md`](PHASE2A_REPORT.md).** The status stays `Partially proved`: rounding is proved only for one step of first order with Rusanov and forward Euler, and that a run passes its tests is not proved. After Phase 1R (owner decision 2026-12-27). Milestones `A2-*` below. `A2-1` (a grid of rows and columns, with numbers of cells at run time, ring or open, as one more mesh; the step size from the rates of the cells; Burgers in 2D; the case `burgers2d-sine` of `CFD_Lean` bit by bit; no line of the interfaces and of the solver changed, `-O3`, `∅` axioms, cold final replay `1372s`, `13.44 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `A2-2` (the gas with two momenta, Rusanov, the CFL rule on the rates of the cells; the case `euler2d-density-wave` of `CFD_Lean` bit by bit; no line of the interfaces and of the solver changed, `-O3`, `∅` axioms, cold final replay `1292s`, `10.05 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `A2-3` (solid walls for the gas in 2D: the wall keeps `K`, and no mass and no energy goes through it (exact numbers); one step with walls gives the numbers of the ring with the mirror image; no line of the interfaces and of the solver changed, `-O3`, `∅` axioms, cold final replay `1047s`, `9.41 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `A2-4` (positivity and rounding in 2D from the theorems of Phase 1R, for one step with Rusanov, first order, forward Euler: only the two models needed new proofs; no line of the interfaces and of the solver changed, `-O3`, `∅` axioms, cold final replay `1036s`, `9.51 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `A2-5` (second order in 2D (minmod in each direction, SSP-RK2) and HLL, also for the gas; three runs bit by bit against `fv2d` of `CFD_Lean` (one case of `CFD_Lean`, two cases written here); no line of the interfaces and of the solver changed, `-O3`, `∅` axioms, cold final replay `1038s`, `13.45 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `A2-6` (lanes along the rows of a grid with no new text and no new proof about the scheme; equal numbers with 1 and with 4 lanes; times on three grids, where 4 lanes are slower, `-O3`, `∅` axioms, cold final replay `1129s`, `13.57 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `A2-7` (whole programs in 2D with a contract on code `0`: the written formulas lead from the first table to the last one, bit by bit, and every state is in `K`, by a test at run time; Burgers and the gas, first and second order, `-O3`, `∅` axioms, cold final replay `1062s`, `13.66 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. The work stops here, as the owner asked. |
| **Phase 1D** | Verified shared-memory multithreading | `Partially proved` | **All milestones closed; report: [`PHASE1D_REPORT.md`](PHASE1D_REPORT.md).** The status stays `Partially proved`: "same numbers" is a theorem for one step, and that a run passes its tests is not proved. After Phase 2B (owner decision 2026-12-28; it changes the order of 2026-12-27). Each thread writes its own part of a list. No reduction: the size of the step stays on one thread. |
| **Phase 2C** | Second order (MUSCL) on triangles | `Partially proved` | **All milestones closed; report: [`PHASE2C_REPORT.md`](PHASE2C_REPORT.md).** The status stays `Partially proved`: the link from the `f64` states to the exact ones, and the order of accuracy, are not proved. After Phase 1D (owner decision 2026-12-29; plan below). A new kind of states at the faces; zero changes of the solver is the goal. |
| **Phase 2B** | Unstructured Euler 2D (triangles) | `Partially proved` | **All milestones closed; report: [`PHASE2B_REPORT.md`](PHASE2B_REPORT.md).** The status stays `Partially proved`: rounding is proved only for one step, and that a run passes its tests is not proved. Before Phase 1D (owner decision 2026-12-28, goals and draft plan below). Zero changes of the solver. `B2-1` (a mesh of triangles from lists as one more mesh, with a proved validator; areas and measures with no rounding error; meshes with one defect are refused; no line of the interfaces and of the solver changed, `-O3`, `∅` axioms, cold final replay `1014s`, `10.09 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `B2-2` (the gas with Rusanov on triangles, from blocks that exist; `fixed-euler-triangles` with lengths and time step times `1/2`, and an own case with 32 uneven triangles, end with the bits of `CFD_Lean`; no line of the interfaces and of the solver changed, `-O3`, `∅` axioms, cold final replay `1021s`, `13.87 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `B2-3` (positivity, conservation and rounding of one step on triangles from the theorems of Phase 1R, on two runs with a smaller time step that also end with the bits of `CFD_Lean`; no line of the interfaces and of the solver changed, `-O3`, `∅` axioms, cold final replay `1019s`, `9.73 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `B2-5` (a whole program on triangles with a contract on code `0`, three runs with the bits of `CFD_Lean`; together with the analysis `B2-4` of MUSCL on triangles, text only (`docs/DESIGN_2B.md`, section 4), `-O3`, `∅` axioms, cold final replay `1033s`, `9.44 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. The work stops here, as the owner asked. |
| **Phase 2D** | Guarded MUSCL for gas on triangles | `Partially proved` | [D2-1](../reviews/D2-1.md) passed both gates and the cold replay. If the average passes the model test, the selected side has positive density and internal energy. A run may still reject an update. [Phase report](PHASE2D_REPORT.md). All 38 eligible earlier checks passed. D1-1, D1-2 and C2-3 remain pending in full due to four-thread runs. |
| **Phase 2F** | One guarded reconstruction per triangle and stage | `Partially proved` | [F2-1](../reviews/F2-1.md) passed both gates and the cold replay. The stage table and face lookup agree with the 2D IEEE rule. Equality of final cells across complete runs is tested. [Phase report](PHASE2F_REPORT.md). |
| **Phase 2G** | Float64 geometry in the original SU2 units | `Partially proved` | [G2-1](../reviews/G2-1.md) through [G2-10](../reviews/G2-10.md) passed both gates and cold replays. Mixed triangles and quads support adaptive first-order Euler or MUSCL and SSP-RK2, slip walls and a prescribed or characteristic far field. Pressure forces and residuals include the endpoint in characteristic mode. With local time steps the first-order NACA0012 run is steady by its diagnostic. The second-order one also is, with the smooth limiter of G2-9. With the limiter of Barth and Jespersen its residual stalls. The driver takes any flux of the interface: Rusanov or HLL. [Guide](GEOMETRY_2G.md). |
| **Phase 3** | MUSCL, limiters, WENO, Roe 3D, median-dual tetrahedra | `Planned` | Individual research milestones. |

## Milestone Closing Log

| ID | Closing SHA | Verdict | Axioms | Warm / Cold Time (2 cores) | Peak RAM | Free Disk (4TB) |
|---|---|---|---|---|---|---|
| `P0-A` | `db946dc` | `ACCEPT` (impl r3) | `∅` | n/a / `40m 48s` | ~`17 GiB` delta | `87 GiB` |
| `P0-B` | `ef4d28c` | `ACCEPT` (impl r1) | `∅` | `14.2s` / `24m 06s` | ~`17 GiB` delta | `99 GiB` |
| `P0-E` | `1aa61ba` | `ACCEPT` (impl r2 + final replay) | `∅` | `25.1s`+`69.1s` / `32m 05s`+`30m 21s` | `14.49 GiB` (`bazel`+`rattle` RSS) | `101 GiB` |
| `B-1` | `a3bb4af` | `ACCEPT` (impl r1 + final replay) | `∅` | `13.0s` / `29m 30s` | `12.88 GiB` (`bazel`+`rattle` RSS) | `100 GiB` |
| `B-2` | `dca9aa0` | `ACCEPT` (impl r1 + final replay) | `∅` | `15.2s` / `30m 37s` | `13.40 GiB` (`bazel`+`rattle` RSS) | `90 GiB` |
| `B-3` | `be39c8c` | `ACCEPT` (impl r1 + final replay) | `∅` | `15.2s` / `30m 13s` | `12.72 GiB` (`bazel`+`rattle` RSS) | `95 GiB` |
| `B-4` | `9d4bbd6` | `ACCEPT` (impl r1 + final replay) | `∅` | `15.9s` / `24m 29s` | `14.40 GiB` (`bazel`+`rattle` RSS) | `92 GiB` |
| `B-5` | `be2663f` | `ACCEPT` (impl r1 + final replay) | `∅` | `14.9s` / `16m 59s` | `14.24 GiB` (`bazel`+`rattle` RSS) | `92 GiB` |
| `0A-1b` | `f096963` | `ACCEPT` (impl r2 + final replay) | `ac`, `lem`, `ml.Base.Choice.eps` (standalone) | `1m 41s` (`run_small`) / `41m 52s` (1st `run_small` on 4TB) | `1.55 GiB` (indiv. proc. RSS) | `39.2 GiB` |
| `0A-1c` | `1dea4b4` | `ACCEPT` (impl r1 + final replay) | `ac`, `lem`, `ml.Base.Choice.eps` (`small`); `∅` (`burgers1d`) | `1m 08s`+`3.1s` / `52m 55s` (cold SSD, `0` USB resets) | `13.10 GiB` (`bazel`+`rattle` RSS) | `38.5 GiB` (4TB) / `72.5 GiB` (SSD) |
| `0A-2b` | `d9c9ff0` | `ACCEPT` (impl r3 + final replay) | `Prim.Axiom.ac`, `Prim.Axiom.lem`, `coded.Choice.eps` | `1m 20s` (Route b `--progressive` 9538 decls) / `18m 04s` (full final replay incl. Route a `over.sh`, `0` USB resets) | `6.92 GiB` (`over.sh`) / `2.92 GiB` (Route b `--progressive`) | `38.4 GiB` (4TB) / `56.4 GiB` (SSD) |
| `0A-3` | `b538a5a` | `ACCEPT` (impl r2 + final replay) | `Prim.Axiom.ac`, `Prim.Axiom.lem`, `coded.Choice.eps` | `1m 11s` (full Lean->AnTT->native `ℝ` bridge replay, `0` USB resets) | `3.32 GiB` (Lean compile) / `0.24 GiB` (AnTT check) | `38.4 GiB` (4TB) / `56.2 GiB` (SSD) |
| `0A-4` | `1408a17` | `ACCEPT` (impl r2 + cold final replay) | `Prim.Axiom.lem`, `coded.Choice.eps` | `3s` warm / `18m 10s` (`1090s`) cold (`0` USB resets) | `13.74 GiB` (`bazel`+`rattle` RSS) | `38.3 GiB` (4TB) / `56.0 GiB` (SSD) |
| `0A-5` | `9ae8cc4` | `ACCEPT` (impl r3 + final replay) | `Prim.Axiom.ac`, `Prim.Axiom.lem`, `coded.Choice.eps` | `7m 41s` (7-tier sweep + inc. edit + disk/bridge, `0` USB resets) | `3.63 GiB` (initial `lake build`) / `2.92 GiB` (`final-replay.log`) | `38.3 GiB` (4TB) / `55.8 GiB` (SSD) |
| `E1-R1` | `e4de23f` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `2s` warm / `17m 14s` (`1034s`) cold (`0` USB resets) | `14.86 GiB` (`bazel`+`rattle` RSS) | `58.7 GiB` (4TB) / `68.4 GiB` (SSD) |
| `E1-R2` | `27325a7` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `3s` warm / `3081s` cold (`0` USB resets) | `13.82 GiB` (`bazel`+`rattle` RSS) | `41.9 GiB` (4TB) / `68.4 GiB` (SSD) |
| `E1-R3` | `e329afd` | `ACCEPT` (impl r1 + final replay) | `Prim.Axiom.lem`, `coded.Choice.eps` (per theorem) | `74s` (sum of timed steps, `0` USB resets) | `3.56 GiB` (Lean compile) | `40.5 GiB` (4TB) / `68.1 GiB` (SSD) |
| `E1-1` | `04d203b` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1251s` cold (`0` USB resets) | `13.53 GiB` (`bazel`+`rattle` RSS) | `40.2 GiB` (4TB) / `68.0 GiB` (SSD) |
| `E1-2` | `2b2aedf` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1331s` cold (`0` USB resets) | `13.60 GiB` (`bazel`+`rattle` RSS) | `38.9 GiB` (4TB) / `67.1 GiB` (SSD) |
| `E1-3` | `ad46721` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1330s` cold (`0` USB resets) | `13.93 GiB` (`bazel`+`rattle` RSS) | `38.9 GiB` (4TB) / `67.1 GiB` (SSD) |
| `E1-4` | `530380b` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1376s` cold (`0` USB resets) | `13.11 GiB` (`bazel`+`rattle` RSS) | `38.9 GiB` (4TB) / `67.1 GiB` (SSD) |
| `E1-5` | `9cdafa5` | `ACCEPT` (impl r1 + final replay) | `Prim.Axiom.lem`, `coded.Choice.eps` | `79s` (sum of timed steps, `0` USB resets) | `3.54 GiB` (Lean check) | `38.9 GiB` (4TB) / `67.1 GiB` (SSD) |
| `E1-6` | `bc0e17c` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1181s` cold (`0` USB resets) | `13.26 GiB` (`bazel`+`rattle` RSS) | `38.8 GiB` (4TB) / `67.1 GiB` (SSD) |
| `F1-1` | `50488f7` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `874s` cold (`0` USB resets) | `13.74 GiB` (`bazel`+`rattle` RSS) | `38.8 GiB` (4TB) / `67.1 GiB` (SSD) |
| `F1-2` | `fe4c8c6` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1077s` cold (`0` USB resets) | `13.66 GiB` (`bazel`+`rattle` RSS) | `37.8 GiB` (4TB) / `67.1 GiB` (SSD) |
| `F1-3` | `fa02a0b` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1302s` cold (`0` USB resets) | `13.40 GiB` (`bazel`+`rattle` RSS) | `37.8 GiB` (4TB) / `67.1 GiB` (SSD) |
| `F1-4` | `57c3e1b` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1256s` cold (`0` USB resets) | `13.16 GiB` (`bazel`+`rattle` RSS) | `37.7 GiB` (4TB) / `67.1 GiB` (SSD) |
| `F1-5` | `0a1801f` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `859s` cold (`0` USB resets) | `13.47 GiB` (`bazel`+`rattle` RSS) | `37.7 GiB` (4TB) / `67.1 GiB` (SSD) |
| `F1-6` | `82e7f8a` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1062s` cold (`0` USB resets) | `13.30 GiB` (`bazel`+`rattle` RSS) | `37.7 GiB` (4TB) / `67.1 GiB` (SSD) |
| `F1-7` | `c0cbd43` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1307s` cold (`0` USB resets) | `12.96 GiB` (`bazel`+`rattle` RSS) | `37.7 GiB` (4TB) / `67.1 GiB` (SSD) |
| `F1-8` | `0c82b03` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `854s` cold (`0` USB resets) | `13.71 GiB` (`bazel`+`rattle` RSS) | `37.7 GiB` (4TB) / `67.1 GiB` (SSD) |
| `S1-1` | `5a6c5d4` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `871s` cold (`0` USB resets) | `12.67 GiB` (`bazel`+`rattle` RSS) | `37.7 GiB` (4TB) / `67.0 GiB` (SSD) |
| `S1-R2` | `423f04f` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `857s` cold (`0` USB resets) | `13.31 GiB` (`bazel`+`rattle` RSS) | `37.7 GiB` (4TB) / `67.0 GiB` (SSD) |
| `S1-2` | `c07926d` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `871s` cold (`0` USB resets) | `13.50 GiB` (`bazel`+`rattle` RSS) | `37.6 GiB` (4TB) / `66.9 GiB` (SSD) |
| `S1-3` | `b3c08a4` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1046s` cold (`0` USB resets) | `13.38 GiB` (`bazel`+`rattle` RSS) | `37.6 GiB` (4TB) / `66.8 GiB` (SSD) |
| `S1-4` | `4bd9847` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `933s` cold (`0` USB resets) | `13.21 GiB` (`bazel`+`rattle` RSS) | `37.6 GiB` (4TB) / `66.9 GiB` (SSD) |
| `S1-5` | `548cce5` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `869s` cold (`0` USB resets) | `13.01 GiB` (`bazel`+`rattle` RSS) | `37.6 GiB` (4TB) / `66.9 GiB` (SSD) |
| `S1-6` | `88ea1c3` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `873s` cold (`0` USB resets) | `13.30 GiB` (`bazel`+`rattle` RSS) | `37.6 GiB` (4TB) / `66.9 GiB` (SSD) |
| `S1-R3` | `917810b` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1389s` cold (`0` USB resets) | `10.85 GiB` (`bazel`+`rattle` RSS) | `37.5 GiB` (4TB) / `66.8 GiB` (SSD) |
| `P1-R1` | `d482794` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `893s` cold (`0` USB resets) | `13.58 GiB` (`bazel`+`rattle` RSS) | `37.5 GiB` (4TB) / `66.8 GiB` (SSD) |
| `P1-1` | `03a25df` | `ACCEPT` (impl r2 + cold final replay) | `∅` | `1389s` cold (`0` USB resets) | `11.64 GiB` (`bazel`+`rattle` RSS) | `35.1 GiB` (4TB) / `66.6 GiB` (SSD) |
| `P1-3` | `8b191c9` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1247s` cold (`0` USB resets) | `10.99 GiB` (`bazel`+`rattle` RSS) | `35.0 GiB` (4TB) / `66.7 GiB` (SSD) |
| `P1-6` | `5b73df4` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1282s` cold (`0` USB resets) | `13.46 GiB` (`bazel`+`rattle` RSS) | `35.0 GiB` (4TB) / `66.8 GiB` (SSD) |
| `P1-7` | `7271b40` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `888s` cold (`0` USB resets) | `13.49 GiB` (`bazel`+`rattle` RSS) | `35.0 GiB` (4TB) / `66.7 GiB` (SSD) |
| `P1-8` | `7440ad1` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `908s` cold (`0` USB resets) | `12.12 GiB` (`bazel`+`rattle` RSS) | `34.9 GiB` (4TB) / `66.6 GiB` (SSD) |
| `V1-2` | `831ee2f` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1501s` cold (`0` USB resets) | `12.86 GiB` (`bazel`+`rattle` RSS) | `34.9 GiB` (4TB) / `66.0 GiB` (SSD) |
| `V1-4` | `988b387` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `994s` cold (`0` USB resets) | `9.39 GiB` (`bazel`+`rattle` RSS) | `34.9 GiB` (4TB) / `66.4 GiB` (SSD) |
| `V1-5` | `b32844c` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1058s` cold (`0` USB resets) | `9.39 GiB` (`bazel`+`rattle` RSS) | `34.9 GiB` (4TB) / `66.1 GiB` (SSD) |
| `V1-6` | `7041faa` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `2276s` cold (`0` USB resets) | `12.10 GiB` (`bazel`+`rattle` RSS) | `34.9 GiB` (4TB) / `66.0 GiB` (SSD) |
| `R1-1` | `d9d8b06` | `ACCEPT` (impl r2 + cold final replay) | `∅` | `960s` cold (`0` USB resets) | `14.25 GiB` (`bazel`+`rattle` RSS) | `36.4 GiB` (4TB) / `66.5 GiB` (SSD) |
| `R1-2` | `8200850` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `946s` cold (`0` USB resets) | `13.31 GiB` (`bazel`+`rattle` RSS) | `36.4 GiB` (4TB) / `66.3 GiB` (SSD) |
| `R1-3` | `e075637` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `992s` cold (`0` USB resets) | `14.00 GiB` (`bazel`+`rattle` RSS) | `36.4 GiB` (4TB) / `57.6 GiB` (SSD) |
| `R1-4` | `b4c49ab` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1521s` cold (`0` USB resets) | `13.74 GiB` (`bazel`+`rattle` RSS) | `36.3 GiB` (4TB) / `57.3 GiB` (SSD) |
| `R1-5` | `daf627e` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1190s` cold (`0` USB resets) | `10.10 GiB` (`bazel`+`rattle` RSS) | `36.6 GiB` (4TB) / `56.5 GiB` (SSD) |
| `R1-6` | `27f2d01` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1229s` cold (`0` USB resets) | `14.35 GiB` (`bazel`+`rattle` RSS) | `36.4 GiB` (4TB) / `56.1 GiB` (SSD) |
| `R1-7` | `7edac69` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1524s` cold (`0` USB resets) | `13.85 GiB` (`bazel`+`rattle` RSS) | `36.2 GiB` (4TB) / `55.1 GiB` (SSD) |
| `A2-1` | `eb1dfbe` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1372s` cold (`0` USB resets) | `13.44 GiB` (`bazel`+`rattle` RSS) | `36.2 GiB` (4TB) / `55.0 GiB` (SSD) |
| `A2-2` | `dafdc3b` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1292s` cold (`0` USB resets) | `10.05 GiB` (`bazel`+`rattle` RSS) | `34.5 GiB` (4TB) / `54.9 GiB` (SSD) |
| `A2-3` | `cd4716e` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1047s` cold (`0` USB resets) | `9.41 GiB` (`bazel`+`rattle` RSS) | `64.7 GiB` (4TB) / `54.9 GiB` (SSD) |
| `A2-4` | `6d63bdc` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1036s` cold (`0` USB resets) | `9.51 GiB` (`bazel`+`rattle` RSS) | `64.0 GiB` (4TB) / `54.9 GiB` (SSD) |
| `A2-5` | `657976b` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1038s` cold (`0` USB resets) | `13.45 GiB` (`bazel`+`rattle` RSS) | `62.9 GiB` (4TB) / `54.7 GiB` (SSD) |
| `A2-6` | `9311a3b` | `ACCEPT` (impl r2 + cold final replay) | `∅` | `1129s` cold (`0` USB resets) | `13.57 GiB` (`bazel`+`rattle` RSS) | `61.5 GiB` (4TB) / `54.6 GiB` (SSD) |
| `A2-7` | `aec4547` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1062s` cold (`0` USB resets) | `13.66 GiB` (`bazel`+`rattle` RSS) | `60.9 GiB` (4TB) / `54.7 GiB` (SSD) |
| `B2-1` | `6445417` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1014s` cold (`0` USB resets) | `10.09 GiB` (`bazel`+`rattle` RSS) | `59.7 GiB` (4TB) / `54.6 GiB` (SSD) |
| `B2-2` | `94994f4` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1021s` cold (`0` USB resets) | `13.87 GiB` (`bazel`+`rattle` RSS) | `58.8 GiB` (4TB) / `54.6 GiB` (SSD) |
| `B2-3` | `6cf927c` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1019s` cold (`0` USB resets) | `9.73 GiB` (`bazel`+`rattle` RSS) | `58.5 GiB` (4TB) / `54.6 GiB` (SSD) |
| `B2-5` | `fd9ce9c` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1033s` cold (`0` USB resets) | `9.44 GiB` (`bazel`+`rattle` RSS) | `57.8 GiB` (4TB) / `54.6 GiB` (SSD) |
| `D1-1` | `3e58ec0` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1045s` cold (`0` USB resets) | `13.86 GiB` (`bazel`+`rattle` RSS) | `51.1 GiB` (4TB) / `54.0 GiB` (SSD) |
| `D1-2` | `8f1e25e` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1158s` cold (`0` USB resets) | `13.77 GiB` (`bazel`+`rattle` RSS) | `50.8 GiB` (4TB) / `53.7 GiB` (SSD) |
| `C2-1` | `5ac8393` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1019s` cold (`0` USB resets) | `9.78 GiB` (`bazel`+`rattle` RSS) | `44.8 GiB` (4TB) / `53.9 GiB` (SSD) |
| `C2-2` | `0c200de` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1057s` cold (`0` USB resets) | `14.17 GiB` (`bazel`+`rattle` RSS) | `44.4 GiB` (4TB) / `53.3 GiB` (SSD) |
| `C2-3` | `0d33364` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `1155s` cold (`0` USB resets) | `10.29 GiB` (`bazel`+`rattle` RSS) | `44.0 GiB` (4TB) / `52.8 GiB` (SSD) |
| `D2-1` | `406f596` | `ACCEPT` (impl r1 + cold final replay) | `∅` | `981s` cold (`0` USB resets) | `9.38 GiB` (combined RSS sample) | `33.3 GiB` (4TB) / `53.2 GiB` (SSD) |
| `F2-1` | `8a50b00` | `ACCEPT` (impl r2 + cold final replay) | `∅` | `1128s` cold (`0` USB resets) | `13.87 GiB` (combined RSS sample) | `29.0 GiB` (4TB) / `53.1 GiB` (SSD) |

## Phase 1A Milestone Plan (Scalar Compressible Euler 1D, Architecture B)

| ID | Scope | `docs/BLOCKS.md` Cell(s) Moved |
|---|---|---|
| `E1-R1` | **Risk 1 (Loops & arrays):** Verified loop over an 80-element array (memory safety, valid indexing, loop invariant; no manual unrolling) | `Mesh (periodic-uniform-1D-80-loop)` `Implementation` (`Planned` → `Implemented`) |
| `E1-R2` | **Risk 2 (`f64` `sqrt` & division):** Verified `f64` sound-speed kernel (`sqrt(gamma * p / rho)`) with explicit domain (`rho > 0`, `p > 0`, `gamma > 1`, finite) | `Model (Euler-ideal-gas-1D)` `Exact-Real Spec` (`Planned` → `Formally specified`) |
| `E1-R3` | **Risk 3 (Euler 1D bridge):** Bridge `CFDLean.Euler1D.step_admissible` to native `reals.Dedekind.ℝ` (`Conservative`/`Primitive` map + `Real.sqrt` across `iso_of_bare`) | `Model (Euler-ideal-gas-1D)` `Lean Correspondence` (`E1-STATE`) & `Flux (Rusanov)` `Lean Correspondence` (`E1-FVP`) (`Planned` → `Fully proved under documented assumptions`) |
| `E1-1` | **State & thermodynamics:** Conservative/primitive conversions, pressure, sound speed (exact-real + `f64` domain contracts) | `Model (Euler-ideal-gas-1D)` `Exact-Real Spec` (`Formally specified` → `Partially proved`) |
| `E1-2` | **Physical flux & wave speeds:** 1D Euler physical flux and Rusanov characteristic wave speed (`|u| + c`) | `Model (Euler-ideal-gas-1D)` `Exact-Real Spec` (`Partially proved` → `Fully proved under documented assumptions`) |
| `E1-3` | **Rusanov numerical flux (Euler 1D):** 3-component Rusanov flux, consistency | `Model (Euler-ideal-gas-1D)` `Implementation` (`Planned` → `Implemented`) |
| `E1-4` | **Complete periodic step, conservation & constant state:** Looped 80-cell periodic Forward Euler step with exact-real conservation (interface flux accounting) & constant-state preservation | `Mesh (periodic-uniform-1D-80-loop)` `Exact-Real Spec` (`Planned` → `Fully proved under documented assumptions`) and `Whole-Program Exec` (`Planned` → `Whole-program verified`); `Boundary (periodic)` / `Time (ForwardEuler)` `Evidence` extended to Euler 1D |
| `E1-5` | **Positivity under justified CFL:** Exact-real invariant-domain positivity (`rho > 0`, `p > 0`) via bridged `CFDLean.Euler1D.step_admissible` | `Model (Euler-ideal-gas-1D)` `Exact-Real Stability` (`Planned` → `Fully proved under documented assumptions`) |
| `E1-6` | **Reference executable & `CFD_Lean` comparison:** Whole-program `-O3` binary running `cases/euler-density-wave.json` (80 cells, `gamma = 2`, adaptive CFL `0.4`, `t = 0.125`) + numerical comparison against `CFD_Lean` | `Model (Euler-ideal-gas-1D)` `Whole-Program Exec` (`Planned` → `Whole-program verified`) |

## Phase 1B Milestone Plan (Quantitative Floating-Point Refinement, Euler 1D)

Written by the implementer on 2026-12-25 from `PROPOSAL.md` "Phase 1B". Each milestone bounds the distance between an IEEE formula of Phase 1A and its exact-real formula, on the state box or the state domain of `E1-1`. Every bound is derived; none is chosen by trial. Target cell: `Model (Euler-ideal-gas-1D)` `FP Error`, unless another one is named.

| ID | Scope | `docs/BLOCKS.md` Cell(s) Moved |
|---|---|---|
| `F1-1` | **Pressure:** rounding error of `pressure_ieee` on the state box | `FP Error` (`Planned` → `Partially proved`) |
| `F1-2` | **Velocity and physical flux:** rounding error of `velocity_ieee`, the momentum flux and the energy flux | `Evidence` extended |
| `F1-3` | **Sound speed and wave speed:** rounding error of `sound_ieee` (square root, pressure not below `2^-10`) and of `\|u\| + c` | `Evidence` extended |
| `F1-4` | **Rusanov face:** rounding error of the three components of `rusanov_f64` | `Evidence` extended |
| `F1-5` | **One step:** rounding error of one cell update on 80 cells | `FP Error` (`Partially proved` → `Fully proved under documented assumptions`) |
| `F1-6` | **Conservation defect:** bound on the change of the totals in one `f64` step | `Mesh (periodic-uniform-1D-80-loop)` `FP Error` (`Planned` → `Fully proved under documented assumptions`) |
| `F1-7` | **Positivity with a margin:** the rounded time step meets the CFL rule of `E1-5`, and the `f64` state stays positive if the exact one has a margin | `Exact-Real Stability` text extended |
| `F1-8` | **Totals over many steps (changed by the owner):** for every number of steps `N`, if the domain check passes at each step, the totals of mass, momentum and energy move by at most `N` times the one-step bound of `F1-6`. For any `N`, not only 95 | to be set in its proposal |

**Owner decision 2026-12-25 (Phase 1B):**
1. `F1-2` to `F1-7` as planned.
2. `F1-8` does not look for a bound on the distance between the `f64` run and the exact run: such a bound grows exponentially and is not useful. `F1-8` proves only what adds up linearly (the totals), for any `N`.
3. `docs/PHASE1B_REPORT.md` has three separate lists: (a) what holds for runs of any length; (b) what holds only while the check at each step passes; (c) what is not proved (the distance from the exact run over many steps). It also says which milestones can be used again with other schemes (HLL, RK2/3, 2D) and which must be done again.
4. At the end of Phase 1B the implementer writes the report and stops. The owner picks the next phase. (Replaced later on the same day: Phase 1S follows without a stop, see below.)

Dependencies: `F1-1` -> `F1-2`, `F1-3` -> `F1-4` -> `F1-5` -> `F1-6`, `F1-7` -> `F1-8`.

## Phase 1S Milestone Plan (Block Structure)

Written by the implementer on 2026-12-25 from the owner decision below. The question: can a new flux or a new execution mode be plugged in without a new loop and new proofs of the loop, and what does it cost in speed?

New code goes in a new folder. `burgers1d/` and `euler1d/` do not change. "Cell" is a cell of `docs/BLOCKS.md`, in the column `Code Interface` unless another one is named. The exact new status of each cell is set in the proposal of the milestone, never above the evidence.

| ID | Scope | `docs/BLOCKS.md` Cell(s) Moved |
|---|---|---|
| `S1-1` | **Cost of the abstraction (was `S1-R1`) and the interface of flux and model:** the same small loop in a concrete and in a generic form, equal results bit by bit, measured time, machine code read (is the flux call inlined?). If traits are slow: other mechanisms. Then the interface with its contracts, exact-real (consistency) and `f64` (finite, IEEE formula). `S1-R1` is merged here because alone it moves no cell | `Flux (Rusanov)` |
| `S1-R2` | **Risk, number of cells:** a proved loop for any number of cells, or the most general form that Rattle allows, with the exact limit and its cause | `Mesh (periodic-uniform-1D)` |
| `S1-2` | **Generic periodic step:** one loop for every flux that meets the contract; conservation of the totals and constant state proved once | `Boundary (periodic)`, `Time (ForwardEuler)` |
| `S1-3` | **Euler on the skeleton:** the final contract of `E1-6`, the same tables, the same 240 values bit by bit, exit code `0`; time against `//euler1d/solver:euler1d_solver` (at most 10% slower) | `Model (Euler-ideal-gas-1D)` |
| `S1-4` | **Burgers on the same skeleton:** the results of `B-2` | `Model (Burgers)`, `Flux (Rusanov)` |
| `S1-5` | **Rounding proofs of Phase 1B on the skeleton:** which ones hold as they are, which ones are done again; easy ones are moved, the others are listed as open work with the reason | `Model (Euler-ideal-gas-1D)` or `Mesh`, set in its proposal |
| `S1-6` | **Cost of a new part:** a third, very simple flux; new lines of code, new lines of proof, build time | `Flux`: the row of the new flux (a real new instance) |
| `S1-R3` | **Risk, abstract execution:** the same small kernel in scalar form and with 4 lanes (`Simd<f64, 4>`); each lane gives the scalar result, or where it differs and why; measured gain; which parts of the proof do not depend on the flux formula | `Execution (scalar-f64)` |

Order: `S1-1` -> `S1-R2` -> `S1-2` -> `S1-3` -> `S1-4` -> `S1-5` -> `S1-6` -> `S1-R3`, then `docs/PHASE1S_REPORT.md`, then stop.

**Owner decision 2026-12-25 (Phase 1S), full text as given:**

~~~text
DECISIONE DEL PROPRIETARIO (2026-12-25): dopo la Fase 1B viene la Fase 1S (struttura a blocchi).
Comincia la 1S da solo appena la 1B è chiusa e `docs/PHASE1B_REPORT.md` è scritto.
Non aspettare una mia risposta. Valgono tutte le regole della MODALITÀ NOTTE:
niente domande, 2 core con `~/.local/bin/agent-cpu --two`, stessi file vietati,
stessi assiomi permessi, commit e push dopo ogni risposta del gate.

=== PERCHÉ ===
Oggi il codice è concreto: un file, 80 celle fisse, Rusanov scritto dentro il ciclo.
Burgers e Euler sono due programmi che non condividono niente.
`docs/BLOCKS.md` dice: "un blocco diventa un'interfaccia solo quando esistono due casi
veri". Ora i due casi esistono (Burgers e Euler). È il momento.
Voglio sapere una cosa prima di scegliere tra fisica (1E, 2A) e velocità (1C, 1D):
si può scrivere il solutore a blocchi, in modo che un flusso nuovo o un modo di
esecuzione nuovo si attacchi senza riscrivere il ciclo e le sue prove? E a che prezzo
in velocità?

=== PRIMA DI TUTTO ===
1. Scrivi questa decisione in `docs/STATUS.md` e aggiungi la "Phase 1S" alla roadmap di
   `PROPOSAL.md`, tra la 1B e la 1C. È un cambio di roadmap deciso da me.
2. Regola anti-deriva: aggiungi a `docs/BLOCKS.md` una colonna "Code Interface"
   (stati della solita lista, tutti `Planned` all'inizio). Ogni milestone della 1S
   deve muovere una cella vera, in questa colonna o in un'altra. Se una prova di
   rischio non muove onestamente nessuna cella, uniscila alla milestone seguente.
   Non inventare celle.
3. Scrivi in `docs/STATUS.md` il piano delle milestone `S1-*`. La lista qui sotto è la
   traccia. Puoi dividerla o unirla, non puoi togliere obiettivi.

=== REGOLE DELLA FASE ===
a. Il codice nuovo va in una cartella nuova. Non modificare `burgers1d/` e
   `euler1d/`: restano il riferimento. Nessuna promessa già chiusa diventa più debole,
   e i loro controlli devono continuare a passare.
b. Le interfacce seguono i contratti di CFD_Lean al pin `ae314335`:
   `.toolchain/cfd_lean_route_b/CFDLean/Exec/FV/Contracts/Blocks/Interfaces.lean`
   (`ModelContract`, `FluxContract`, `MeshContract`, `BoundaryContract`,
   `TimeContract`). Scrivi nel record dove segui e dove ti allontani, e perché.
c. Ogni soglia va scritta nel record PRIMA di misurare, come in `0A-5`.
   Soglia di velocità: il programma a blocchi può metterci al massimo il 10% in più
   del programma concreto di oggi, stesso caso, stessi 2 core. Scrivi nel record come
   misuri (ripetizioni, mediana) prima di farlo.
d. Rattle può passare tipi e metodi del codice generico mentre il programma gira
   (`rattle/rattle/docs/REFERENCE.md`, "Generic code is compiled once"). Per questo
   la velocità va misurata e il codice macchina va guardato: la chiamata al flusso è
   stata messa in linea, sì o no?
e. Se i trait risultano lenti, non fermarti. Prova un altro meccanismo (per esempio
   le macro con contratti di `rattle/rattle/docs/MACROS.md`, o interfaccia solo nelle
   specifiche e nelle prove con codice concreto per ogni caso). Scrivi nel rapporto
   quale meccanismo vince e quanto costa ognuno.

=== MILESTONE (TRACCIA) ===
`S1-R1` Rischio, costo dell'astrazione. Lo stesso piccolo ciclo scritto in modo
   concreto e in modo generico (trait con contratto, funzione passata come argomento).
   Stessi risultati bit per bit. Tempo misurato e codice macchina controllato.
`S1-R2` Rischio, numero di celle. Un ciclo dimostrato per un numero di celle
   qualsiasi (o il più generale che Rattle permette), al posto di `[f64; 80]`.
   Se non si può, scrivi il limite esatto e la sua causa.
`S1-1` Interfaccia del flusso e del modello: contratto in numeri reali esatti
   (consistenza) e contratto `f64` (finito, formula IEEE).
`S1-2` Passo periodico generico: un ciclo solo, che accetta ogni flusso che rispetta
   il contratto. Conservazione dei totali e stato costante dimostrati UNA volta, per
   ogni flusso che rispetta il contratto.
`S1-3` Euler attaccato allo scheletro. Stesso contratto finale di `E1-6`, stesse
   tabelle, stessi 240 valori bit per bit, codice di uscita 0. Tempo rispetto a
   `//euler1d/solver:euler1d_solver`, con la soglia del punto c.
`S1-4` Burgers attaccato allo STESSO scheletro. Stessi risultati di `B-2`.
   Con due casi sullo stesso scheletro l'interfaccia è vera.
`S1-5` Le prove di arrotondamento della 1B: quali valgono ancora sullo scheletro senza
   rifarle, quali vanno rifatte. Porta quelle che passano con poco lavoro. Le altre
   scrivile come lavoro aperto, con il motivo.
`S1-6` Costo di un pezzo nuovo. Aggiungi un terzo flusso molto semplice (per esempio
   Lax-Friedrichs con velocità fissa). Misura: righe nuove di codice, righe nuove di
   prova, tempo di build. Questo numero è la risposta a "quanto costa aggiungere
   fisica".
`S1-R3` Rischio, esecuzione astratta. Lo stesso nucleo di calcolo eseguito in due
   modi: uno scalare e uno a 4 corsie (`Simd<f64, 4>`), su un nucleo piccolo.
   Dimostra che ogni corsia dà il risultato scalare, oppure scrivi dove differisce
   e perché. Misura il guadagno. Di' quali parti della prova non dipendono dalla
   formula del flusso.

=== ALLA FINE ===
Scrivi `docs/PHASE1S_REPORT.md`, con parole semplici:
1. la struttura: quali blocchi sono interfacce vere, quali no;
2. tabella dei tempi: concreto contro a blocchi, per Euler e Burgers;
3. cosa è dimostrato una volta sola e cosa va rifatto per ogni pezzo nuovo;
4. il costo misurato del terzo flusso (`S1-6`);
5. la risposta alla mia domanda: il lavoro di velocità (SIMD, thread) si può scrivere
   una volta e riusare con altra fisica? Sì, no, o in parte, con i fatti che lo
   provano;
6. cosa consigli come fase seguente, con al massimo 2 opzioni.
Poi fermati. La fase seguente la scelgo io.
~~~

**Owner addition 2026-12-25 (Phase 1S, changes `S1-5` and the final report), full text as given:**

````text
AGGIUNTA DEL PROPRIETARIO alla Fase 1S (2026-12-25). Non fermare il lavoro in corso.
Scrivi questa aggiunta in `docs/STATUS.md` accanto alla decisione della 1S.
Valgono le regole della MODALITÀ NOTTE: niente domande.

=== PERCHÉ ===
I limiti della 1B in cima alla catena valgono solo per un caso: 80 celle, gamma 2,
`dx = 1/80`, CFL 0.4, tempo finale `1/8`. Così servono poco. Voglio sapere quanto di
quei limiti diventa generale sullo scheletro nuovo.

=== COSA CAMBIA IN `S1-5` ===
1. Per ogni limite della 1B (`F1-1` ... `F1-8`) scrivi una tabella con una riga per
   parametro: numero di celle, gamma, `dx`, CFL, tempo finale, stato iniziale, scatola
   del dominio. Per ogni parametro di' se è LIBERO o FISSO.
2. Per ogni parametro FISSO scrivi la causa esatta, una di queste:
   - è una costante nel codice;
   - la prova usa quel numero (di' dove);
   - è un limite di Rattle (di' quale).
   E scrivi quanto costa liberarlo: poco, medio, molto, con il motivo.
3. Dove costa poco, porta il limite sullo scheletro con il parametro libero.
   Primo candidato: i totali (`F1-6`, `F1-8`) con il numero di celle e il tempo finale
   liberi. Se il limite dipende dal parametro, scrivi la formula, non un numero.
4. Nessun limite già chiuso diventa più debole. Se liberare un parametro richiede un
   limite più largo, tieni anche quello vecchio.
5. Solo una stima, senza farlo: cosa serve per chiudere il buco del margine di `F1-7`
   (il passo esatto ha il margine)? Di' se si chiude sul dominio di oggi o se serve un
   dominio più stretto, e perché.

=== NEL RAPPORTO `docs/PHASE1S_REPORT.md` ===
Aggiungi una sezione "Quanto sono generali i limiti di arrotondamento", con la tabella
del punto 1 e una frase finale chiara: con lo scheletro di oggi, per quali casi
(celle, gamma, CFL, tempo finale) posso dichiarare i limiti senza lavoro nuovo.
````

## Phase 1E and Phase 1C Milestone Plan (Physics on the Skeleton, then Lanes)

Written by the implementer on 2026-12-25 from the owner decision below. The owner changed the order: Phase 1E comes before Phase 1C, with no stop between them. After the report of Phase 1C the work stops.

Code goes in `blocks1d/`. `euler1d/` and `burgers1d/` do not change. The checks `S1-*` must still pass, and each Evidence says so. "Cell" is a cell of `docs/BLOCKS.md`, in the column `Code Interface` unless another one is named; a row marked "new" is added when its milestone closes. The exact new status of each cell is set in the proposal of the milestone, never above the evidence.

| ID | Scope | `docs/BLOCKS.md` Cell(s) Moved |
|---|---|---|
| `P1-R1` | **Number of cells chosen at run time:** the same proved loop, time against the version with a constant `N`; if Rattle does not allow it, the exact limit, its cause and the most general form that is possible | `Mesh (periodic-uniform-1D)` |
| `P1-1` | **Reconstruction block:** constant value and MUSCL with minmod on one loop; constant state and conservation proved once for every reconstruction that meets the contract | `Reconstruction (piecewise-constant)`, `Reconstruction (MUSCL-minmod)` (new) |
| `P1-2` | **Time method block:** forward Euler and SSP-RK2 on one time loop; SSP-RK2 is a combination of Euler steps, so the proofs of the step are used again; SSP-RK3 only if it is cheap | `Time (ForwardEuler)`, `Time (SSP-RK2)` (new) |
| `P1-3` | **HLL flux for `Gas`:** `f64` contract, consistency, and the cost as in `S1-6` (lines of code, lines of proof, changes of the skeleton) | `Flux (HLL)` (new) |
| `P1-4` | **Boundary block:** periodic and one that is not periodic (free outflow or wall) on one loop; the totals change only by the fluxes at the ends | `Boundary (periodic)`, `Boundary (outflow or wall)` (new) |
| `P1-5` | **Mesh block:** second case, periodic mesh with cells of different widths | `Mesh (periodic-uniform-1D)`, `Mesh (periodic-nonuniform-1D)` (new) |
| `P1-6` | **Positivity closed for Rusanov, forward Euler, first order:** a stricter test before each step; if the test passes, the new `f64` state has positive density and pressure; the exact theorem is tied to the `f64` cells by the verifier. For HLL, MUSCL and RK2: what is proved and what is not | `Flux (Rusanov)` and `Model (Euler-ideal-gas-1D)`, column set in the proposal |
| `P1-7` | **Rounding bounds in the interface:** an optional law that ties the exact flux of a block to its `f64` flux with a bound; from it the bounds of the step and of the totals are proved once. Applied to Rusanov; to HLL if it is cheap, if not it is open work with the reason | `Flux (Rusanov)` |
| `P1-8` | **Whole programs:** at least two new cases that combine the new parts, with a final contract on exit code `0`, as `E1-6` | the rows of the parts that each program uses, whole-program column |
| `V1-1` | **Measurement first:** the face loop of the skeleton, scalar against 4 lanes, thousands of cells. A gain is a gain only if 4 lanes take at most `0.80` of the scalar time. Machine code of the scalar program read. Exit rule of the owner: if no loop passes and the compiler already does it, only `V1-2` and `V1-3` follow, then the report. It moves no cell alone, so its gate is joined to `V1-2`; the measurement is still done first and its rule is applied first | joined to `V1-2` |
| `V1-2` | **`ModelBlock` and `FluxBlock` once for every number of lanes** (`Lanes<W>`), scalar is `W = 1`; each lane equals the scalar IEEE result; which proofs are used again without a change | `Execution (scalar-f64)`, `Execution (AVX2-SIMD)` |
| `V1-3` | **Burgers with lanes on the skeleton:** the same numbers bit by bit as the scalar program | `Execution (AVX2-SIMD)` |
| `V1-4` | **Euler (`Gas`, Rusanov) with lanes:** division and square root; the same numbers bit by bit, the same contract as `E1-6` | `Execution (AVX2-SIMD)` |
| `V1-5` | **The new parts of Phase 1E with lanes:** HLL, MUSCL with minmod, SSP-RK2, the boundary that is not periodic, the mesh with different widths, and the rest when the number of cells is not a multiple of 4; for each part: no new proof, few, or it does not work, and why | `Execution (AVX2-SIMD)` |
| `V1-6` | **Whole programs with lanes:** the cases of `P1-8` and of `E1-6`, the same results bit by bit, the same contracts, a table of times | `Execution (AVX2-SIMD)`, whole-program column |

**Joined on 2026-12-25 by the implementer (allowed by the owner: "Puoi dividere o unire"):** `P1-2`, `P1-4` and `P1-5` are done in the record `P1-1`, because the four blocks sit in one loop and each interface needs two real cases. No goal is left out. `P1-8` must also run the reference case `burgers-square-wave.json` of `CFD_Lean` (cells of different widths, MUSCL without a limiter, a step that adapts), because the blocks of `P1-1` cannot run it alone (owner rule d). MUSCL without a limiter is not named in the scope of Phase 1E in `PROPOSAL.md`: the proposal of `P1-8` must show that it is inside the roadmap under owner rule d, or park it for the owner. `P1-8` must also put the Python program of the expected numbers of `P1-1` (`reviews/P1-1.md`) in `scripts/` and run it in its check block.

**Limits of time for `V1-5` and `V1-6`, written on 2026-12-26 before the first measurement of these milestones (owner rule e):** whole steps, 4 lanes against the scalar solver of today, median CPU time.
- "Gain" is said only if the ratio is at most `0.80` in every series.
- "Not slower" is said only if the ratio is at most `1.10`, tested by a check line.
- A case over `1.10` is reported as slower. It gets no check line, and the record names it.
- Every measured case is reported, with 4096 cells, with 80 cells and for the whole programs of `V1-6`.

**Joined on 2026-12-26 by the implementer (allowed by the owner: "Puoi dividere o unire"):** `V1-1` and `V1-3` are done in the record `V1-2`. The measurement of `V1-1` was done first: 4 lanes take `0.56` to `0.61` (Burgers) and `0.54` to `0.59` (gas) of the time of the face loop of the solver (measured on a first draft of the loop, `blocks1d/face_lanes`, not on the library `blocks1d/lanes`), and that loop has no 4-lane arithmetic from the compiler. So the exit rule does not apply, and Phase 1C goes on with all its milestones. Against the fastest scalar form that we wrote (not in the solver), the gain is smaller: Burgers about `0.76`, gas between `0.80` and `0.87`, so the gas does not meet `0.80` there. The exit rule gives the same answer with both bases, because Burgers passes with both. The numbers get their check with `V1-2`. No goal is left out.

Order: `P1-R1` -> `P1-1` -> `P1-2` -> `P1-3` -> `P1-4` -> `P1-5` -> `P1-6` -> `P1-7` -> `P1-8` -> `docs/PHASE1E_REPORT.md` -> `V1-1` -> `V1-2` -> `V1-3` -> `V1-4` -> `V1-5` -> `V1-6` -> `docs/PHASE1C_REPORT.md`, then stop.

**Path rule of the owner (2026-12-26, added to the night rules; it holds for the implementer and for every helper agent).** Full text:

> REGOLA DEL PROPRIETARIO SUI PERCORSI.
> Nella repo `.toolchain` è un collegamento verso l'SSD. Ogni scrittura che passa da lì
> fa uscire una finestra di permesso che tu non vedi, e il lavoro si ferma.
> 1. Per il tuo banco di lavoro usa sempre il percorso vero:
>    `/media/rausa/cfdrattle_tc/toolchain/work_poli/`
>    Mai `.toolchain/work_poli/`.
> 2. Dai la stessa regola a ogni aiutante che lanci.
> 3. Scrivi questa regola in `docs/STATUS.md` accanto alle regole della notte.

**Owner decision 2026-12-25, evening (Phases 1E and 1C), full text as given:**

~~~text
DECISIONE DEL PROPRIETARIO (2026-12-25, sera): dopo la Fase 1S vengono due fasi di
fila, senza fermarsi in mezzo:
  1. Fase 1E — fisica sullo scheletro a blocchi (ID `P1-*`);
  2. Fase 1C — velocità: le corsie (`Simd<f64, 4>`) dentro il solutore, applicate
     anche ai pezzi nuovi della 1E (ID `V1-*`).
Nella roadmap la 1E passa prima della 1C. È un cambio di ordine deciso da me.
Comincia subito. Valgono tutte le regole della MODALITÀ NOTTE: niente domande, 2 core
con `~/.local/bin/agent-cpu --two`, stessi file vietati, stessi assiomi permessi,
commit e push dopo ogni risposta del gate. Una milestone bloccata (8 giri, o un limite
vero) va in `docs/STATUS.md` sotto "Parked — needs owner", e tu vai avanti con la
seguente.

=== PERCHÉ ===
La 1S ha mostrato che i blocchi non costano velocità e che un flusso nuovo si attacca
senza toccare lo scheletro. Restano quattro blocchi con un solo caso: griglia, bordo,
ricostruzione, metodo nel tempo. E restano tre buchi: il numero di celle è fisso
quando si compila, la positività in `f64` non è chiusa, i limiti di arrotondamento non
sono nell'interfaccia. La 1E chiude questi punti. Poi la 1C porta le corsie nel
solutore vero, anche sui pezzi nuovi, e misura se c'è un guadagno.

=== PRIMA DI TUTTO ===
1. Scrivi questa decisione in `docs/STATUS.md` (testo intero) e cambia l'ordine nella
   roadmap di `PROPOSAL.md`: 1S, 1E, 1C, 1D.
2. Scrivi in `docs/STATUS.md` il piano delle milestone `P1-*` e `V1-*`, con la cella
   di `docs/BLOCKS.md` che ognuna muove. Le liste qui sotto sono la traccia. Puoi
   dividere o unire. Non puoi togliere obiettivi. Una prova di rischio che non muove
   una cella vera va unita alla milestone seguente.

=== REGOLE DELLE DUE FASI ===
a. Il codice sta in `blocks1d/`. Puoi estendere lo scheletro. Non modificare
   `euler1d/` e `burgers1d/`. Nessuna promessa già chiusa diventa più debole: i
   controlli `S1-*` devono passare ancora, e lo dici nell'Evidence.
b. Regola di `docs/BLOCKS.md`: un blocco diventa interfaccia quando ha due casi veri.
   Ogni blocco nuovo della 1E deve finire con due casi che girano sullo stesso ciclo.
c. Le interfacce seguono CFD_Lean al pin `ae314335`
   (`.toolchain/cfd_lean_route_b/CFDLean/Exec/FV/Contracts/Blocks/Interfaces.lean`,
   e i file `MusclKernel`, `LimiterKernel`, `FV1DUnifiedSSP`, `NonuniformKernel`,
   `FV/Instances/BurgersHLL` in `CFDLean/Exec/`). Scrivi dove segui e dove no.
d. Dove CFD_Lean ha un caso di riferimento in `cases/` (per esempio
   `burgers-sine-minmod.json`), il programma verificato deve dare gli stessi numeri
   bit per bit. Dove non c'è, dillo, e non inventare un riferimento.
e. Ogni soglia va scritta nel record PRIMA di misurare. Lo scheletro esteso può
   metterci al massimo il 10% in più di prima sui casi della 1S.
f. I teoremi in numeri esatti (positività, SSP, limitatori) puoi prenderli da
   CFD_Lean con il ponte dell'Architettura B, con gli assiomi permessi. Il codice
   `f64` e il codice macchina restano dimostrati in Rattle con zero assiomi.
g. Regola di uscita della 1C: vedi `V1-1`.

=== FASE 1E, MILESTONE (TRACCIA) ===
`P1-R1` Numero di celle scelto mentre il programma gira (non costante di
   compilazione). Lo stesso ciclo dimostrato, tempo contro la versione con `N`
   costante. Se Rattle non lo permette, scrivi il limite esatto e la causa, e
   proponi la forma più generale possibile.
`P1-1` Blocco Ricostruzione: interfaccia con due casi, valore costante e MUSCL con
   un limitatore (minmod). Dimostrato una volta: lo stato costante resta costante e
   la conservazione non cambia, per ogni ricostruzione che rispetta il contratto.
`P1-2` Blocco Metodo nel tempo: interfaccia con due casi, Eulero in avanti e
   SSP-RK2. SSP-RK2 scritto come combinazione di passi di Eulero, così le prove del
   passo si riusano. SSP-RK3 solo se costa poco.
`P1-3` Flusso HLL per il modello `Gas` (ha una divisione e dei rami): contratto
   `f64`, consistenza. Misura il costo come in `S1-6`: righe di codice, righe di
   prova, modifiche allo scheletro.
`P1-4` Blocco Bordo: interfaccia con due casi, periodico e uno non periodico
   (uscita libera o parete). Scrivi la legge giusta: i totali cambiano solo per i
   flussi ai bordi.
`P1-5` Blocco Griglia: secondo caso, griglia periodica non uniforme.
`P1-6` Positività chiusa per Rusanov con Eulero in avanti, primo ordine: aggiungi il
   controllo più stretto prima di ogni passo (quello stimato in
   `docs/PHASE1S_REPORT.md`) e dimostra: "se il controllo passa, il nuovo stato `f64`
   ha densità e pressione positive". Collega il teorema esatto alle celle `f64` con
   il verificatore, non a occhio. Per HLL, MUSCL e RK2 di' cosa è dimostrato e cosa
   no.
`P1-7` Limiti di arrotondamento nell'interfaccia: una legge opzionale che lega il
   flusso esatto di un blocco al suo flusso `f64` con un limite. Da quella legge i
   limiti del passo e dei totali si dimostrano UNA volta. Applicala a Rusanov. Per
   HLL fallo se costa poco, se no scrivilo come lavoro aperto con il motivo.
`P1-8` Programmi interi verificati: almeno due casi nuovi che combinano i pezzi
   nuovi (per esempio Burgers con MUSCL e minmod, Euler con HLL e SSP-RK2), con
   contratto finale sul codice di uscita `0`, come `E1-6`.
Alla fine scrivi `docs/PHASE1E_REPORT.md` con parole semplici: quali blocchi sono
interfacce vere adesso, cosa è dimostrato una volta sola, il costo misurato di ogni
pezzo nuovo, cosa non è dimostrato. Poi continua con la 1C senza fermarti.

=== FASE 1C, MILESTONE (TRACCIA) ===
`V1-1` Prima una misura. Il ciclo delle facce dello scheletro, scalare contro 4
   corsie, con tante celle da uscire dal rumore (migliaia). Soglia: è un guadagno
   solo se le 4 corsie usano al massimo 0.80 del tempo scalare. Guarda il codice
   macchina del programma scalare: il compilatore usa già 4 corsie da solo?
   REGOLA DI USCITA: se nessun ciclo passa la soglia e il compilatore lo fa già da
   solo, fai solo `V1-2` e `V1-3`, scrivi il rapporto con i fatti, e fermati.
`V1-2` `ModelBlock` e `FluxBlock` scritti una volta per ogni numero di corsie
   (`Lanes<W>` della `S1-R3`). Il caso scalare è `W = 1`. Dimostrato: ogni corsia è
   uguale al risultato scalare IEEE. Così conservazione, limiti e contratti finali
   valgono senza rifarli. Di' quali prove hai riusato senza toccarle.
`V1-3` Burgers con le corsie sullo scheletro: stessi numeri bit per bit del
   programma scalare.
`V1-4` Euler (`Gas`, Rusanov) con le corsie: divisione e radice quadrata. Stessi
   numeri bit per bit, stesso contratto di `E1-6`.
`V1-5` I pezzi nuovi della 1E con le corsie: HLL (i rami diventano selezioni),
   MUSCL con minmod, SSP-RK2, il bordo non periodico, la griglia non uniforme, e il
   resto quando il numero di celle non è multiplo di 4. Per ogni pezzo: funziona
   senza prove nuove, con poche, o non funziona, e perché.
`V1-6` Programmi interi con le corsie: i casi di `P1-8` e il caso di `E1-6`, stessi
   risultati bit per bit, stessi contratti. Tabella dei tempi scalare contro corsie
   per ogni caso.
Alla fine scrivi `docs/PHASE1C_REPORT.md` con parole semplici:
1. il guadagno misurato per ogni caso, anche se è zero;
2. cosa è stato scritto e dimostrato una volta sola per tutte le fisiche;
3. cosa ha chiesto lavoro nuovo per ogni pezzo;
4. cosa non è dimostrato;
5. cosa consigli dopo, con al massimo 2 opzioni.
Poi fermati. La fase seguente la scelgo io.
~~~

## Phase 2B Goals and Draft Plan (Triangles)

**Owner decision 2026-12-28:** Phase 2B comes next, then Phase 1D. This changes the order of 2026-12-27. The owner gave the go on 2026-12-28: alone, with the rules of Phase 2A, until `docs/PHASE2B_REPORT.md`. Text of the owner:

~~~text
Scelgo la Fase 2B, triangoli. Poi la 1D, thread. Cambierei quindi l'ordine del 27 dicembre.

La 2A ha confermato che il solutore è riutilizzabile sulle griglie cartesiane. I triangoli sono la prova più impegnativa di questa architettura. Conviene affrontarla prima di parallelizzare i cicli e le relative dimostrazioni.

Per la 2B fisserei questi obiettivi:

1. Validatore verificato delle griglie triangolari.
2. Gas 2D con Rusanov al primo ordine, sul solutore esistente.
3. Conservazione, positività e arrotondamenti riutilizzando i teoremi della 1R.
4. Confronto bit per bit con CFD_Lean.
5. Analisi separata di MUSCL, perché i triangoli non hanno lati opposti.

Ho già individuato un ostacolo concreto. Il caso fixed-euler-triangles.json di CFD_Lean contiene componenti dei vettori area pari a 2, mentre AreaOk ammette al massimo 1 in valore assoluto. Inoltre il passo temporale di riferimento supera la soglia di safe_step. Bisognerà distinguere il confronto numerico dalla prova di positività.

Terrei come obiettivo zero modifiche al solutore, documentando ogni eventuale eccezione.

Ho verificato il codice e i dati di riferimento, senza modificare il repository né avviare la fase. Prima di partire resta da rinnovare il login del revisore.
~~~

**The two obstacles (looked at by the implementer on 2026-12-28; a small Python calculation, not a proof and not a run of the solver):**

- **Area.** The limit is in the trait `Mesh` (`area_ok`), so it also holds for a run that only compares numbers. Way out with no change of the interfaces: lengths and `dt` times `1/2`, so areas times `1/2` and volumes times `1/4`. All factors are powers of two. In the calculation the new cells have the same bits as with the lengths of the case. This must be confirmed in Rattle and against `fv2d`.
- **Time step.** With `dt = 0.125`, half the sum of the speeds times `dt` over the volume is about `1.107` in cell 0 and `0.640` in cell 1. The limit is about `1`, so `safe_step` must refuse this step. The largest step is about `0.1129` for the exact theorem. (Corrected at the end of `B2-2`: `safe_step` keeps one half as room for the rounding, so its largest step is about `0.056`.) So there are two runs: the case of `CFD_Lean` with its own `dt`, for the bits only; and the same mesh with a smaller step (planned `0.0625`; used `0.03125`), a case written here, for positivity and rounding.

**Draft plan (each record fixes the exact text at its proposal gate):**

| ID | Scope |
|---|---|
| `B2-1` | **The mesh:** cells, faces and boundaries from lists; a verified validator. If it gives `true`, the laws of `Mesh` hold: numbers in range, each face on the right cells, areas of each cell add to zero, volumes positive. Meshes that must be refused are part of the tests |
| `B2-2` | **The gas with Rusanov, first order, on the existing solver:** `fixed-euler-triangles` bit by bit, with the scaled lengths |
| `B2-3` | **Conservation, positivity and rounding** from the theorems of Phase 1R, on the run with the smaller step |
| `B2-4` | **MUSCL, analysis only:** what `Pairs` asks, why a triangle does not have it, what another law needs. No code |
| `B2-5` | **Whole program** with a contract on code `0`; the older checks again; `docs/PHASE2B_REPORT.md`, then stop |

## Phase 1D Draft Plan (Threads)

**Owner decision 2026-12-29:** go for Phase 1D, option 1 of section 6 of [`PHASE2B_REPORT.md`](PHASE2B_REPORT.md): threads on the 2D solver, with the faces of a mesh cut into parts. The same rules as in Phase 2B; at most two cores. The question was "Parto con la Fase 1D, opzione 1, con le stesse regole della 2B?", and the owner answered "Vai". The work stops after `docs/PHASE1D_REPORT.md`.

**The idea:** each thread writes only its own part of the faces, then only its own part of the cells, and reads the rest. No number is added up by two threads, so the order of the threads cannot change a bit.

**Draft plan (each record fixes the exact text at its proposal gate; the implementer may split or join):**

| ID | Scope |
|---|---|
| `D1-1` | **The faces in parts:** the fluxes of all faces, computed by several threads on parts that do not overlap, with the same contract as `fluxes` of the solver. This is the risk: threads inside code that is generic in the flux, the mesh and the states |
| `D1-2` | **The cells in parts:** the new cells and the run-time test; one whole step on threads; a theorem that says: the numbers are those of the step on one core |
| `D1-3` | **The time loop and whole programs:** grids and triangles, with 1, 2 and 4 parts, the same bits as the closed cases; a contract on code `0` |
| `D1-4` | **Times** with one and two threads (at most two cores, no limit on a time); the older checks again; `docs/PHASE1D_REPORT.md`, then stop |

**What was joined:** the record `D1-1` holds `D1-1` and `D1-2` of this plan. The record `D1-2` holds `D1-3` and the times of `D1-4`.

**Progress:** `D1-1` (the loops of a step in parts, one thread for each part, for every flux, mesh, kind of states and number of lanes; the numbers are those of the step on one core, bit by bit, if both steps pass their tests; no line of the interfaces and of the solver changed, `-O3`, `∅` axioms, cold final replay `1045s`, `13.86 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `D1-2` (the time loop on threads, with the promises of the closed one; five closed runs again with 1, 2 and 4 threads and a contract on code `0`; times with 1 and 2 threads, `-O3`, `∅` axioms, cold final replay `1158s`, `13.77 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. The work stops here, as the owner asked.

## Phase 2D and the next steps

**Owner decision recorded 2026-12-30.** After discussing a gas guard for
triangles, performance and real meshes, the owner wrote “Io farei 2F prima di 2E”,
“I confronti prestazionali con altri codici possono arrivare anche più in là”
and “Poi continuiamo come concordato con le implementazioni”. This resumes
work after the stop recorded for Phase 2C. The agreed order is 2D, 2F, 2E.
The owner authorised the read-only Claude reviews for 2D and 2F. Work on this
host uses the shared CPU launcher with at most two workers. Use of CFDHub is
still under discussion.

| Phase | Scope |
|---|---|
| 2D | Gas on triangles. Check all three reconstructed states at each stage. If any fails, use the cell average on all three sides. The counterexample, proofs, numerical cases and whole program share [D2-1](../reviews/D2-1.md). |
| 2F | [F2-1](../reviews/F2-1.md) prepares three guarded side states once per triangle and stage. Both solver paths share the face loop. [Results and limits](PHASE2F_REPORT.md) include the four pending four-thread runs. Comparisons with other codes remain deferred. |
| 2E | [Mixed meshes and SU2 boundary markers](PHASE2E_REPORT.md). Both milestones accepted and cold-replayed. Four legacy executions still require four threads. |

**Phase 2E decision recorded 2026-12-30.** The owner asked “Il codice gira
su griglie con elementi sia triangolari che quadrilateri?” and accepted
the proposed extension with “Vai pure”. The owner also authorised the
read-only Claude reviews and replays for 2E. The agreed order is per-cell
connectivity, validation and its proofs, first order on a mixed mesh
([E2-1](../reviews/E2-1.md)), then MUSCL with its limiter and staged gas
guard, followed by importing meshes and their boundary markers. Keep the
side count independent of the dimension. The two-core local limit stands.

**E2-1 accepted and cold-replayed** at `a70b571`. The solver takes the
number of sides from each cell. The [mesh laws and first-order tests](../reviews/E2-1.md)
cover triangles and quadrilaterals in the same grid. The mixed gas step
matches all twelve reference values with one and four SIMD lanes. The
cold build and run took 965 s with zero axioms. The D1-1 replay
covered contracts and negative proofs only.

**E2-2 accepted and cold-replayed** at `2ea5a8f`. [The gas reconstruction](../reviews/E2-2.md)
uses one gradient and limiter per component and one guard per cell at
each stage. The SU2 front end handles triangle and quad cells, free
outflow and axis-aligned slip walls. The driver runs one SSP-RK2 step.
The cold build and execution took 995 s with zero axioms. All ten
import and numerical tests passed. [Regression index](../reviews/E2-2.regressions.log)
covers 40 full groups and three partial groups under the local two-core
limit. The [phase report](PHASE2E_REPORT.md) lists the four pending
executions and gives commands to run the mixed program.

## Phase 2G decision

On 2026-12-31 the owner wrote “Vai con la 2G, partiamo dalla geometria in Float64 senza scalare la mesh. Sempre con 2 core in locale. Autorizzo Claude anche per le revisioni della 2G.”

Start with [G2-1](../reviews/G2-1.md) on the original coordinates of mixed SU2 meshes. Keep the two-core local limit. CFDHub and comparisons with other solvers stay deferred.

On 2027-01-01 the owner authorised read-only review by `codex-poli` for 2G when Claude is unavailable. The [first implementation review](../reviews/G2-1.implementation-1.md) used this exception while Claude was at its weekly limit. Claude [accepted the second round](../reviews/G2-1.implementation-2.md) after quota renewal.

On 2027-01-01 the owner replied “Vai” to the next step, [G2-2](../reviews/G2-2.md), coupling the Float64 geometry to the common gas solver.

On 2027-01-01 the owner requested oblique slip walls and far-field conditions in [G2-3](../reviews/G2-3.md). “Vai con la G2-3, sempre con 2 core in locale.”

On 2027-01-01 the owner wrote “Vai con tutte e 3 gli step” for
[G2-4](../reviews/G2-4.md) (adaptive stepping and residuals),
G2-5 (MUSCL, Barth–Jespersen and SSP-RK2) and G2-6 (characteristic
far field, aerodynamic coefficients and convergence checks).
The local two-core limit continues.

On 2027-01-02 the owner wrote “Pusha tutto. Poi sia 1 che 2” for local
time stepping ([G2-7](../reviews/G2-7.md)) and then the gas guard on
physical meshes (G2-8). Implementer of both: Claude, `claude-opus-5-6`.

On 2027-01-02 the owner chose option 1, a smooth limiter, with a doubt:
“1 anche se non sono sicuro che un limitatore liscio aiuti e sia meglio
freezare il limitatore dopo un po'”. A prototype compared both
([G2-9](../reviews/G2-9.md)). Implementer: Claude, `claude-opus-5-6`.

On 2027-01-02 the owner chose mesh refinement and then better fluxes:
“1. Poi 2 e magari anche Roe, WENO, JST”, and added: “Cerchiamo di fare
le cose fatte bene, tutto verificato e niente hardcoded, rispettando
l'approccio modulare”. First milestone: [G2-10](../reviews/G2-10.md),
the driver for any flux, with HLL. Implementer: Claude, `claude-opus-5-6`.

**G2-1 accepted and cold-replayed** at [`7e7b8c0`](../reviews/G2-1.final-replay.log).
The clean build and run took 1005 s with zero axioms. The [geometry
command](GEOMETRY_2G.md) passed on the 10216 original QuickStart
NACA0012 cells and on two quadrilateral meshes and their mixed
variants. The exact sum of the rounded vectors had a nonzero component
in 645 NACA0012 cells. Every defect was within its local bound.

**G2-2 accepted and cold-replayed** at [`7dafada`](../reviews/G2-2.final-replay.log).
The [Float64 gas diagnostic](GEOMETRY_2G.md#g2-2--one-gas-step) uses the
unchanged solver loops for one first-order Rusanov step with forward
Euler. The new `Mesh<2>` proves exact closure on the reference shape.
`area_is` now belongs to `NearMesh`. All four earlier implementations
retain that law. The [ten checks](../reviews/G2-2.replay-1.log) passed.
The clean build and run took 1063 s with zero axioms. The [post-clean
checks](../reviews/G2-2.post-clean.log) passed on the rebuilt programs.

On the original NACA0012 mesh the independent scalar calculation
matched all 10,216 states and 15,449 face speeds bit for bit in both
trials. Uniform input was unchanged. For alternating density, 9,137
cells changed at a maximum CFL of about 0.04626. All markers used
outflow, including the airfoil. The [2E command](PHASE2E_REPORT.md)
continues to use its lattice.

**G2-3 accepted and cold-replayed** at [`4aaaba9`](../reviews/G2-3.final-replay.log).
The [marked step](GEOMETRY_2G.md#g2-3--slip-walls-and-a-prescribed-far-field)
adds oblique slip walls and a uniform prescribed far field at gamma
1.4. The trace selection and successful binary64 wall result are
proved. The real pressure flux transmits no mass, energy or
tangential momentum and matches the Euler flux at zero normal
momentum. The [four checks](../reviews/G2-3.replay-1.log) passed.
The clean build and run took 1062 s with zero axioms. All 33 SU2
tests passed [after cleaning](../reviews/G2-3.post-clean.log).

On the unscaled QuickStart mesh at Mach 0.8 and incidence 1.25°,
only the 200 cells adjacent to the airfoil changed. The maximum
CFL was 0.03376644. The [scalar reference](../reviews/G2-3.supplement.log)
matched all state components, face speeds and fluxes bit for bit.
Every wall face had zero mass and energy transport. This is one
first-order step. A coupled rounding bound is still open.

**G2-4 accepted and cold-replayed** at [`ef18366`](../reviews/G2-4.final-replay.log).
The clean build and run took 1069 s with zero axioms. The [gate](../reviews/G2-4.replay-1.log)
and [post-clean checks](../reviews/G2-4.post-clean.log) passed.
The native [adaptive march](GEOMETRY_2G.md#g2-4--adaptive-march-and-residuals)
chooses one dt per step on mixed geometry using current restored
speeds, and measures four residuals before each update. The local
binary64 contracts exclude the global minimum and successor sum.
The [original profile](../reviews/G2-4.naca.log) reached t = 0.01186574
after 1,000 steps. The density residual dropped from 981.64 to
44.99, while the y momentum residual rose from 17.13 to 40.27.
The post-clean check reproduced these numbers and all 40 tests.

**G2-5 accepted and cold-replayed** at [`75d4f10`](../reviews/G2-5.final-replay.log).
The clean build and run took 1079 s with zero axioms. The [gate](../reviews/G2-5.replay-1.log)
and [post-clean checks](../reviews/G2-5.post-clean.log) passed.
The [second-order option](GEOMETRY_2G.md#g2-5--muscl-and-ssp-rk2)
uses cell centroids, a least-squares fit, Barth–Jespersen limiting
and SSP-RK2. Each stage checks its own CFL on the same global dt.
A second-stage CFL violation permits one retry at half dt.
The [original profile](../reviews/G2-5.naca.log) reached t = 0.00965078
after 1,000 accepted steps at Mach 0.8 and incidence 1.25°.
All 48 tests passed after cleaning. The run gives no accuracy
or convergence-rate guarantee.

**G2-6 accepted and cold-replayed** at [`c8d1011`](../reviews/G2-6.final-replay.log).
The clean build and run took 1071 s with zero axioms. The [gate](../reviews/G2-6.replay-1.log)
and [post-clean checks](../reviews/G2-6.post-clean.log) passed.
The [characteristic far field](GEOMETRY_2G.md#g2-6--characteristic-far-field-and-pressure-forces)
supports both orders. The program measures gauge pressure forces
and residuals through the endpoint. The 57 tests passed after
cleaning, including decreasing density errors on three square
grids for both orders. The [original NACA0012](../reviews/G2-6.naca.log)
completed 10,000 second-order steps at Mach 0.8 and incidence 1.25°.
The last 100 samples failed both the residual and force stability
tests. The endpoint CL = 0.097919 and CD = 0.106178 are transient
pressure coefficients. These checks do not establish profile
accuracy or mesh convergence.

**G2-7 accepted and cold-replayed** at [`091c1b2`](../reviews/G2-7.final-replay.log).
The clean build and run took 1138 s with zero axioms. The [gate](../reviews/G2-7.replay-1.log)
and all 65 [post-clean tests](../reviews/G2-7.post-clean.log) passed.
[Local time steps](GEOMETRY_2G.md#g2-7--local-time-steps-for-steady-flow)
are for steady flow only. On the original NACA0012 at Mach 0.8 and
1.25°, 40,000 steps of [order one](../reviews/G2-7.naca-1.log) bring the
largest residual from 2768.22 to 6.44e-7 in 107 s: CL = 0.189970,
CD = 0.053155. With [order two](../reviews/G2-7.naca-2.log) the forces
settle near CL = 0.3295 and CD = 0.0219, but the residual stops falling,
so the diagnostic says not converged. No comparison with other codes.

**G2-8 accepted and cold-replayed** at [`17d2a6f`](../reviews/G2-8.final-replay.log).
The clean build and run took 1212 s with zero axioms. The [gate](../reviews/G2-8.replay-1.log)
and all 71 [post-clean tests](../reviews/G2-8.post-clean.log) passed.
With the [gas guard](GEOMETRY_2G.md#g2-8--gas-guard) a cell with a bad
reconstructed state uses its average on all sides for that stage. On the
original NACA0012 at Mach 3 with local time steps, order two
[stops](../reviews/G2-8.naca-plain.log) without it and does
[20,000 steps](../reviews/G2-8.naca-guard.log) with it. That run is not
steady. A bad average still stops a run.

**G2-9 accepted and cold-replayed** at [`9a0b833`](../reviews/G2-9.final-replay.log).
The clean build and run took 1251 s with zero axioms. The [gate](../reviews/G2-9.replay-1.log)
and all 78 [post-clean tests](../reviews/G2-9.post-clean.log) passed.
With the [smooth limiter](GEOMETRY_2G.md#g2-9--smooth-limiter) 100,000
local steps of order two on the original NACA0012 at Mach 0.8 and 1.25°
bring the largest residual [from 2768 to 2.6e-8](../reviews/G2-9.naca-long.log):
CL = 0.326580, CD = 0.022776. At Mach 3 the run [does not converge](../reviews/G2-9.naca-mach3.log).
No comparison with other codes and no mesh refinement.

**G2-10 accepted and cold-replayed** at [`add6316`](../reviews/G2-10.final-replay.log).
The clean build and run took 1257 s with zero axioms. The [gate](../reviews/G2-10.replay-1.log)
and all 86 [post-clean tests](../reviews/G2-10.post-clean.log) passed.
The driver is generic in the flux, and `--flux hll` selects HLL. A
[mesh study](GEOMETRY_2G.md#mesh-refinement-on-the-naca0012) compares it
with SU2. The run with HLL on the finer mesh was stopped before its forces
were steady, and no order of accuracy is measured.

### Open proof gaps of Phase 2G

The owner said on 2027-01-02 that a theorem that does not cover the real
run is not good enough: “non mi piace”, and “la cosa delle dimostrazioni
devi segnartela”. So this list stays current, and each final report names
what is open. Today the program tests every new state at run time and
stops on a bad one. That is a test, not a proof.

The theorem that exists (R1-3, R1-5, G2-7): in real numbers, one
first-order Euler step keeps density and pressure positive under the CFL
condition, if each face obeys the law of its flux.

| Gap | What is missing | Order |
|---|---|---|
| Wall | The wall uses a flux of pressure only. Its law is not proved. | 1 |
| Characteristic far field | No proof that the outside state is good, or a theorem under the test that the program already does. | 1 |
| Second order | The theorem is for first order. The runs of the mesh study are of order two. | after HLLC |
| Rounding | The theorem is in real numbers. The program uses `f64`. | after HLLC |
| Loops of the driver | No theorem says that the faces, the time step and the update of the run are those of the theorem. | after HLLC |

Order agreed with the owner: wall and far field, then the flux HLLC, then
Roe. JST and WENO need a design note first.

## Phase 2C Draft Plan (Second Order on Triangles)

**Owner decision 2026-12-29:** option 1 after Phase 1D: "Secondo ordine (MUSCL) sui triangoli", with the same rules as in Phase 1D; at most two cores. The owner answered "1". The work stops after `docs/PHASE2C_REPORT.md`.

**Draft plan (each record fixes the exact text at its proposal gate; the implementer may split or join):**

| ID | Scope |
|---|---|
| `C2-1` | **The exact theorem:** cells with any number of sides are cut into parts, one for each side; every new cell stays in `K`; gradients and factors on triangles in exact numbers |
| `C2-2` | **The code:** gradient, factor of Barth and Jespersen and states at the sides in `f64`, as one more `Traces`; Burgers and the gas on triangles, with the test of the states at run time |
| `C2-3` | **Whole programs** with a contract on code `0`, threads, a smooth case to compare first and second order, times; the older checks again; `docs/PHASE2C_REPORT.md`, then stop |

**Progress:** `C2-1` (the exact theorem for second order on cells with any number of sides, and on triangles; equal shares work on every mesh, so the interfaces needed no new law; the factor of Barth and Jespersen in exact numbers; no line of the interfaces and of the solver changed, `-O3`, `∅` axioms, cold final replay `1019s`, `9.78 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `C2-2` (the gradient, the factor of Barth and Jespersen and the states at the sides in `f64`, as one more `Traces`; a linear field comes back bit by bit; Burgers and the gas run on triangles; no line of the interfaces and of the solver changed, `-O3`, `∅` axioms, cold final replay `1057s`, `14.17 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. `C2-3` (a whole program with a contract on code `0`, with 1, 2 and 4 threads; a smooth bump, measured: on 64 x 64 squares second order is about 67 times nearer to the exact answer than first order; times; no line of the interfaces and of the solver changed, `-O3`, `∅` axioms, cold final replay `1155s`, `10.29 GiB` RSS, `USB_RESETS=0`) **ACCEPTED** & cold-replayed. The work stops here, as the owner asked.

## Phase 1R and Phase 2A Milestone Plan (Reorder, then the Gas in 2D)

Written by the implementer on 2026-12-27 from the owner decision below. New order of the phases: 1S, 1E, 1C, 1R, 2A, 1D. The work stops after `docs/PHASE2A_REPORT.md`, or after `docs/PHASE1R_REPORT.md` if the exit rule of Phase 1R applies.

New code goes in the new folder `blocks/`. `blocks1d/`, `euler1d/` and `burgers1d/` do not change, and the checks `S1-*`, `P1-*` and `V1-*` must pass again at the end of each phase. Times are measured and written down, but no limit on a time rejects a milestone. "Cell" is a cell of `docs/BLOCKS.md`; a row marked "new" is added when its milestone closes. The exact new status of each cell is set in the proposal of the milestone, never above the evidence.

| ID | Scope | `docs/BLOCKS.md` Cell(s) Moved |
|---|---|---|
| `R1-0` | **The design, before the code:** each field of each contract of `CFD_Lean` (followed, changed or left out, and why); the shape of the folders; which new piece replaces each piece of `blocks1d/` | none alone, so it is joined to `R1-1`; the design is still written first |
| `R1-1` | **The safe set in the interface:** the model declares `K` (exact states) and proves that it is convex; its flux takes the face (oriented area); the numerical flux has the law of `FluxContract` (`rate_nonneg`, `owner`, `neighbor`), proved for Rusanov once for every model; models Burgers (an interval) and the gas (positive density and pressure) | `Model (Burgers)`, `Model (Euler-ideal-gas-1D)`, `Flux (Rusanov)`: Exact-Real Stability and Code Interface |
| `R1-2` | **Mesh of cells and faces with area**, with the law of `MeshContract`; boundary with the law of `BoundaryContract`; cases: ring with equal cells, cells of different widths, periodic, free outflow; number of cells chosen at run time; loops by rows are allowed, but proved against the general contract | `Mesh (periodic-uniform-1D)`, `Mesh (periodic-nonuniform-1D)`, `Boundary (periodic)`, `Boundary (outflow)`: Exact-Real Spec and Code Interface |
| `R1-3` | **The theorem, once:** with the contracts and the CFL condition the exact step stays in `K`; then once for every method with convex weights (forward Euler, SSP-RK2, SSP-RK3); conservation and constant state once | `Time (ForwardEuler)`, `Time (SSP-RK2)`, `Time (SSP-RK3)`, and the mesh and boundary rows: Exact-Real Stability |
| `R1-4` | **From exact numbers to `f64`, once for every flux with the law `NearFlux`:** rounding bounds of the step and of the totals on the new solver; if the test before the step passes, the new `f64` cell is in `K`; the formula of the margin; what is used again from `P1-6` and `P1-7` | `Flux (Rusanov)`, `Mesh`, `Boundary`, `Time (ForwardEuler)`: FP Error |
| `R1-5` | **HLL and MUSCL with minmod in the same scheme:** the law of `FluxContract` for HLL (the signals bound the wave speeds); the reconstruction contract of `HO/Interfaces.lean` for MUSCL; the largest step that is needed | `Flux (HLL)`, `Reconstruction (MUSCL-minmod)`: Exact-Real Stability |
| `R1-6` | **Lanes on the new solver:** model and flux written once for `W` lanes, scalar is `W = 1` with no second text; positivity and bounds hold with lanes with no new proofs | `Execution (scalar-f64)`, `Execution (AVX2-SIMD)`: Code Interface, Exact-Real Stability and FP Error |
| `R1-7` | **Whole programs on the new solver:** the cases of `E1-6` and `P1-8`, same bits; the contract on code `0` also says that every state is in `K`; times against `blocks1d/`, with no limit; then `docs/PHASE1R_REPORT.md` | the rows of the parts that each program uses: Whole-Program Exec |
| `A2-1` | **Cartesian 2D mesh** as a case of the mesh block, `nx` and `ny` chosen at run time; first model: 2D advection or 2D Burgers, with one reference case bit by bit | `Mesh (cartesian-2D)` (new), `Model (Advection-2D or Burgers-2D)` (new) |
| `A2-2` | **Gas in 2D** (density, two momenta, energy) with Rusanov and the 2D CFL rule; `euler2d-density-wave` bit by bit | `Model (Euler-ideal-gas-2D)` (new) |
| `A2-3` | **A physical boundary** (wall or free outflow) next to the periodic one | `Boundary (wall or outflow, 2D)` (new) |
| `A2-4` | **Positivity and rounding in 2D** from the theorems of Phase 1R; how many new lines of proof, and why | `Model (Euler-ideal-gas-2D)`, `Mesh (cartesian-2D)`: Exact-Real Stability and FP Error |
| `A2-5` | **Second order in 2D:** MUSCL with minmod in each direction, SSP-RK2, HLL; for each piece: no new proofs, few, or it does not work, and why | `Reconstruction (MUSCL-minmod)`, `Flux (HLL)`, `Time (SSP-RK2)`: Code Interface |
| `A2-6` | **Lanes along the rows:** the same bits as the scalar code; times on three meshes, with no limit | `Execution (AVX2-SIMD)` |
| `A2-7` | **Whole programs:** at least `euler2d-density-wave` and one case `burgers2d-*`, with a contract on code `0` that also says "every state is in `K`"; then `docs/PHASE2A_REPORT.md` | the rows of the parts that each program uses: Whole-Program Exec |

Order: `R1-0` -> `R1-1` -> `R1-2` -> `R1-3` -> `R1-4` -> `R1-5` -> `R1-6` -> `R1-7` -> `docs/PHASE1R_REPORT.md` -> (exit rule) -> `A2-1` -> `A2-2` -> `A2-3` -> `A2-4` -> `A2-5` -> `A2-6` -> `A2-7` -> `docs/PHASE2A_REPORT.md`, then stop.

**Exit rule (owner):** if `R1-3` and `R1-4` do not close at least for Rusanov, first order, forward Euler on the new solver, the work stops after `docs/PHASE1R_REPORT.md` and Phase 2A does not start.

**Open work, not done now (owner, point 3):** scalar loops on small grids. The owner does not want this step in these two phases.

**Confirmed (owner, point 1):** the summary of the design choices of 2026-12-24 in this file is right.

**Rule on helper agents (owner, 2026-12-27, added to the night rules, next to the path rule):**

1. Helper agents are allowed.
2. Never end the turn if a helper is the only thing to wait for. Wait for it in the foreground, with a time limit, and do other work of your own in the meantime.
3. If a helper does not answer within 30 minutes, stop it and do its work yourself.
4. The path rule stays: always use `/media/rausa/cfdrattle_tc/toolchain/work_poli/`.

**Owner decision 2026-12-27 (Phases 1R and 2A), full text as given:**

~~~text
DECISIONI DEL PROPRIETARIO (2026-12-27).
1. Confermo il riassunto delle scelte del 2026-12-24 in `docs/STATUS.md`.
2. Prima del 2D c'è una fase di riordino: Fase 1R. Poi la Fase 2A (gas in 2D).
   La 1D (thread) viene dopo. Nuovo ordine: 1S, 1E, 1C, 1R, 2A, 1D.
3. In queste due fasi la velocità non mi interessa. Misura i tempi e scrivili, ma
   nessuna soglia sui tempi boccia una milestone. Il passo "cicli scalari sulle
   griglie piccole" non si fa ora: scrivilo come lavoro aperto.
4. Lavori da solo, senza farmi domande. Ti fermi dopo `docs/PHASE2A_REPORT.md`
   (o prima, vedi la REGOLA DI USCITA della 1R).

=== PERCHÉ LA 1R ===
Il revisore esterno ha confrontato `blocks1d/` con `CFD_Lean`. La forma è giusta: 7
blocchi che si montano. Le promesse no. In `CFD_Lean` ogni blocco promette una cosa
sull'insieme sicuro `K` (densità e pressione positive), e UN teorema
(`firstOrder_mem`) dice che ogni combinazione resta in `K`, per ogni griglia. In
Rattle `K` non c'è nell'interfaccia. Per questo la positività è un debito caso per
caso. In più: tre copie dei cicli (`core`, `cells`, `scheme`), con arrotondamento e
positività attaccati a `core`; il gas scritto 4 volte (`euler`, `gas`,
`euler_bounds`, `positive`); ogni fisica scritta due volte (scalare e corsie); la
griglia a forma di 1D (una faccia per cella); 47 cartelle mischiate.

=== PRIMA DI TUTTO ===
a. Scrivi questo testo intero in `docs/STATUS.md` e cambia l'ordine in `PROPOSAL.md`.
b. Scrivi in `docs/STATUS.md` il piano delle milestone `R1-*` e `A2-*`, con la cella
   di `docs/BLOCKS.md` che ognuna muove. Le liste sotto sono la traccia. Puoi dividere
   o unire. Non puoi togliere obiettivi. Una milestone che non muove una cella va
   unita alla seguente.

=== REGOLA IN PIÙ PER LA MODALITÀ NOTTE ===
La notte del 25 sei stato fermo 11 ore: aspettavi un aiutante bloccato su una
finestra di permesso che nessuno vedeva.
1. Gli aiutanti sono permessi.
2. Non chiudere mai il turno se l'unica cosa che aspetti è un aiutante. Aspettalo in
   primo piano, con un limite di tempo, e intanto fai altro lavoro tuo.
3. Se un aiutante non risponde entro 30 minuti, fermalo (è tuo) e fai tu il suo lavoro.
4. Scrivi questa regola in `docs/STATUS.md` accanto alle regole della notte.
La regola sui percorsi resta: usa sempre `/media/rausa/cfdrattle_tc/toolchain/work_poli/`.

=== REGOLE DELLE DUE FASI ===
a. Valgono tutte le regole di prima: gate automatico, 2 core con
   `~/.local/bin/agent-cpu --two <comando>`, file protetti, politica degli assiomi.
b. Il codice nuovo sta in una cartella nuova (per esempio `blocks/`), ordinata:
   interfacce, modelli, flussi, griglie, programmi, misure, ognuno al suo posto.
   `blocks1d/`, `euler1d/` e `burgers1d/` restano fermi: non li modifichi, e i loro
   controlli (`S1-*`, `P1-*`, `V1-*`) devono passare ancora alla fine di ogni fase.
c. UN SOLO solutore. Ogni modello e ogni flusso è una libreria, scritto UNA volta.
   Mai dentro un programma. Arrotondamento e positività si dimostrano sul solutore
   che gira, non su una copia.
d. Segui `CFD_Lean` al pin `ae314335`, in
   `.toolchain/cfd_lean_route_b/CFDLean/Exec/FV/Contracts/Blocks/`:
   `Interfaces.lean` (`StateOps`, `ModelContract`, `FluxContract`, `MeshContract`,
   `BoundaryContract`, `TimeContract`), `FirstOrder.lean` (`firstOrder_mem`),
   `Instances/Fluxes.lean` (`rusanov_fluxContract`), `Instances/Euler2D.lean`,
   `Extension/HLL.lean`, `HO/Interfaces.lean` (`ReconstructionContract`).
   Per ogni campo di ogni contratto scrivi: seguito, cambiato, o lasciato fuori, e
   perché.
e. I teoremi in numeri esatti puoi dimostrarli in Rattle o prenderli da `CFD_Lean`
   con il ponte dell'Architettura B. Per ogni teorema scrivi quale strada hai preso e
   quali assiomi escono nel verdetto. Solo quelli permessi.
f. Dove `CFD_Lean` ha un caso in `cases/`, stessi numeri bit per bit. Dove non c'è,
   dillo, e non inventare un riferimento.
g. Dove una prova non chiude, non indebolire la frase. Scrivi "non dimostrato" e il
   motivo, e lascia un controllo mentre il programma gira.

=== FASE 1R, MILESTONE (TRACCIA) ===
`R1-0` Il disegno, scritto prima del codice: la tabella della regola d; la forma
   delle cartelle; per ogni pezzo di `blocks1d/` quale pezzo nuovo lo sostituisce.
`R1-1` L'insieme sicuro nell'interfaccia. Il modello dichiara `K` (stati esatti) e
   dimostra che è convesso. Il flusso del modello prende la faccia (area con verso),
   come in `CFD_Lean`, così il 2D non cambia l'interfaccia. Il flusso numerico ha la
   legge di `FluxContract` (`rate_nonneg`, `owner`, `neighbor`). Dimostrala per
   Rusanov UNA volta per ogni modello. Modelli: Burgers (un intervallo) e gas
   (densità e pressione positive).
`R1-2` Griglia a celle e facce con area, con la legge di `MeshContract` (misura
   positiva, facce chiuse). Bordo con la legge di `BoundaryContract` (il valore fuori
   resta in `K`). Casi: anello con celle uguali, celle di larghezza diversa,
   periodico, uscita libera. Numero di celle scelto mentre il programma gira. I cicli
   possono essere fatti a righe, ma sono dimostrati contro il contratto generale.
`R1-3` IL teorema, una volta sola: con i contratti di modello, flusso, griglia e
   bordo, e la condizione CFL, il passo esatto resta in `K`. Poi, una volta sola per
   ogni metodo con pesi convessi (`TimeContract`): vale per Eulero in avanti,
   SSP-RK2 e SSP-RK3. Conservazione e stato costante: una volta sola, come oggi.
`R1-4` Dai numeri esatti a `f64`, una volta sola per ogni flusso con la legge
   `NearFlux` (dalla `P1-7`): limiti di arrotondamento del passo e dei totali sul
   solutore nuovo; e "se il controllo prima del passo passa, la nuova cella `f64` è
   in `K`". Scrivi la formula del margine. Di' cosa riusi da `P1-6` e `P1-7`.
`R1-5` HLL e MUSCL con minmod dentro lo stesso schema: la legge di `FluxContract`
   per HLL (serve che i segnali limitino le velocità delle onde) e il contratto di
   ricostruzione di `HO/Interfaces.lean` per MUSCL. Scrivi il passo massimo che serve.
`R1-6` Corsie sul solutore nuovo. Modello e flusso scritti UNA volta per `W` corsie;
   lo scalare è `W = 1`, senza un secondo testo. Positività e limiti valgono con le
   corsie senza prove nuove.
`R1-7` Programmi interi sul solutore nuovo: i casi di `E1-6` e di `P1-8`, stessi
   bit. Il contratto sul codice `0` dice anche che ogni stato è in `K`. Misura i tempi
   contro `blocks1d/` e scrivili (nessuna soglia).
Alla fine scrivi `docs/PHASE1R_REPORT.md` con parole semplici:
1. la tabella "contratto di `CFD_Lean` → legge in Rattle";
2. cosa è dimostrato una volta sola per ogni combinazione;
3. una tabella: per ogni combinazione (flusso, ricostruzione, metodo nel tempo,
   bordo, griglia) positività e arrotondamento sono dimostrati, controllati mentre
   gira, o aperti;
4. quante righe servono ora per una fisica nuova;
5. i tempi misurati; cosa non è dimostrato.
REGOLA DI USCITA: se `R1-3` e `R1-4` non chiudono almeno per Rusanov, primo ordine,
Eulero in avanti sul solutore nuovo, fermati dopo il rapporto e non iniziare la 2A.
Se chiudono, continua con la 2A senza fermarti.

=== FASE 2A, MILESTONE (TRACCIA) ===
Il 2D deve essere una griglia nuova e un modello nuovo, non un solutore nuovo.
Segui anche `CFDLean/Exec/Euler2D.lean`, `CFDLean/Exec/PeriodicMesh2D.lean`,
`CFDLean/Exec/FV/Reconstruction2D.lean`,
`CFDLean/Exec/FV/Contracts/Periodic2DBalance.lean`.
`A2-1` Griglia cartesiana 2D come caso del blocco Griglia, con `nx` e `ny` scelti
   mentre il programma gira. Primo modello: avvezione 2D o Burgers 2D, con un caso
   `advection2d-*` o `burgers2d-*` bit per bit.
`A2-2` Gas 2D (densità, due quantità di moto, energia) con Rusanov e regola CFL 2D.
   Caso `euler2d-density-wave` bit per bit.
`A2-3` Un bordo fisico (parete o uscita libera) oltre al periodico.
`A2-4` Positività e arrotondamento in 2D: devono uscire dai teoremi della 1R. Scrivi
   quante righe di prova nuove sono servite, e perché.
`A2-5` Secondo ordine in 2D: MUSCL con minmod per direzione, SSP-RK2, HLL. Per ogni
   pezzo: funziona senza prove nuove, con poche, o non funziona, e perché.
`A2-6` Corsie lungo le righe: stessi bit dello scalare. Tempi su tre griglie
   (piccola, media, grande), scritti nel rapporto (nessuna soglia).
`A2-7` Programmi interi verificati: almeno `euler2d-density-wave` e un caso
   `burgers2d-*`, con contratto sul codice `0` che dice anche "ogni stato è in `K`".
Alla fine scrivi `docs/PHASE2A_REPORT.md` con parole semplici:
1. quante righe delle interfacce e del solutore sono cambiate per fare il 2D
   (l'obiettivo è zero);
2. cosa è stato riusato senza toccarlo, e cosa no;
3. i tempi misurati;
4. cosa non è dimostrato;
5. due opzioni per la fase dopo, con la tua scelta.
Poi fermati.
~~~

## Host Environment & Resource Log

- **CPU:** Intel Core i7-9700 (8 cores, AVX2 + FMA, no AVX-512)
- **RAM:** 62 GiB total (~42 GiB available)
- **Storage:** Toolchain & caches isolated on `/media/rausa/4TB/SU2_Versions/CFD_Rattle/.toolchain/` (70 GiB free before bootstrap; `/` and `/home` untouched)
- **Concurrency policy:** Max 2 CPU threads (`taskset -c 0,1`, `JOBS=2`, `CARGO_BUILD_JOBS=2`, Bazel `--jobs=2`)
- **Bootstrap timing & footprint:** Complete on 2026-12-22 (`taskset -c 0,1`, `JOBS=2`): Stage 0 (`antt`) 18m 40s + Stages 1–5 ~7h 41m (~8h 00m total). Output `rattle/rattle/build/rattle` (107 MB, SHA-256 `f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0`, Stages 4 & 5 byte-identical). Footprint: `rattle/rattle/build/` = 7.4 GiB, `.toolchain/` = 1.1 GiB; `/media/rausa/4TB` free space = 93 GiB.
- **Resource guard rule (owner decision 2026-12-23, updated for SSD loop image):**
  - **CPU:** `taskset -c 0,1` around the entire execution, `JOBS=2`, `CARGO_BUILD_JOBS=2`.
  - **Time:** a single `timeout -k 30 43200` (12h) around the entire execution.
  - **Storage roots:** `.toolchain/` may reside in the ext4 loop image mounted at `/media/rausa/cfdrattle_tc` (backed by `/media/rausa/Extreme SSD/cfd_rattle_toolchain.img`). Allowed roots for `phase0a_guard`: `/media/rausa/4TB/` and `/media/rausa/cfdrattle_tc/`. Only recreatable artifacts (toolchains, caches, work directories) live in the loop image; logs and evidence remain in `reviews/` inside the repository. `/` and `/home` remain off-limits.
  - **Disk:** before each heavy step and at the end, available bytes inside the loop image `/media/rausa/cfdrattle_tc` `>= 5368709120` (5 GiB) and available bytes on `/media/rausa/4TB` `>= 10737418240` (10 GiB). This replaces the earlier 30 GiB threshold on `/media/rausa/4TB`. Continuous polling is not required; a dip between two checks is not detected.
  - **Cache location:** environment variables point inside `.toolchain/`. Guards protect against mistakes on a single-user machine, not against a hostile state.
- **Incident log — `~/.elan` write on 2026-12-23 (21:51–21:52 CET):** During `0A-2b` diagnostics, the implementation agent ran an ad-hoc command `(cd /media/rausa/4TB/SU2_Versions/CFD_Rattle/.toolchain/cfd_lean_route_a && /media/rausa/4TB/SU2_Versions/CFD_Rattle/.toolchain/elan/bin/lean --version)` **without** `source scripts/env_lean.sh` (`ELAN_HOME` unset). The `elan` proxy defaulted to `~/.elan`, appended `/media/rausa/cfdrattle_tc/toolchain/cfd_lean_route_a` to `~/.elan/known-projects` (`21:51:54`), and began downloading `leanprover--lean4---v4.35.0` into `~/.elan/tmp/` and `~/.elan/toolchains/` (`leanprover--lean4---v4.35.lock`). The agent terminated the download at `21:51:57` and removed `~/.elan/tmp/*`, `~/.elan/toolchains/leanprover--lean4---v4.35.0`, and `~/.elan/toolchains/leanprover--lean4---v4.35.lock` (`21:52:05–21:52:25`); the line appended to `~/.elan/known-projects` remains (untouched per owner instruction 2026-12-24). **Preventive rule (effective 2026-12-24):** every `lean`, `lake`, or `elan` invocation — including ad-hoc commands — runs only after `source scripts/env_lean.sh` and verifying that `command -v elan` and `lean --print-prefix` resolve under `.toolchain/elan`.
- **Owner decisions (2026-12-24):**
  - **Architecture B accepted:** "Architettura B accettata. La riga disco passa con 0,19 GB di margine e solo con la regola di esclusione di `reviews/0A-5.md`; il totale completo era 46,49 GB." After the approved cleanup below, the measured full host total (`.toolchain/` `25.63 GB` + `rattle/rattle/build` `7.83 GB` + `phase0a/rattle_bridge_smoke/generated` `0.01 GB`) is **`33.47 GB`** (`33.74 GB` including a `0.27 GB` active tier work directory).
  - **Approved cleanup (2026-12-24):** Verified `scripts/mount_toolchain.sh --check` (`OK`) and `realpath` for each target, then deleted `.toolchain.hdd` (real dir on 4TB, `21.14 GB`), `.toolchain/work_0a1`, `.toolchain/work_0a2_{a_compat,a_over,b_compat,b_prog}`, `.toolchain/work_0a3{,_ml}`, `.toolchain/cfd_lean_route_a`, and `.toolchain/lean435_small`. Free space before → after cleanup: `/media/rausa/4TB`: `41,147,826,176` B (`38.32 GiB`) → **`63,061,172,224` B (`58.73 GiB`)**; `/media/rausa/cfdrattle_tc`: `59,917,373,440` B (`55.80 GiB`) → **`73,186,963,456` B (`68.16 GiB`)**.
  - **Phase 1A gate reviewer (2026-12-24):** For all of Phase 1A, use `REVIEWER=claude` (`claude-poli`), recorded in every milestone record; do not invoke `codex`.
  - **Implementer and gate reviewer (2026-12-24, evening; replaces the reviewer account above):** "Implementatore: Claude su claude-poli. Revisore del gate: `REVIEWER=claude` su claude-personal. Stessa famiglia perché codex-poli non ha crediti."
  - **Phase 1A design choices (2026-12-24, night instructions to the implementer; summary, not a quote):** 80 cells, fixed. Initial condition: a constant table in the source generated from `cases/euler-density-wave.json`; it is data, so only `Numerically tested`. If the state cannot be proved to stay in the safe domain for all steps, test it at every step and end with a non-zero code when it leaves; contract: "codice 0 implica che ogni passo è rimasto nel dominio". The time loop has a maximum number of steps.

## Disk Budget & Upstream Target Feasibility (`/media/rausa/4TB`)

- **Measured free space (2026-12-23):** `/media/rausa/4TB` has **53.3 GiB** (`57,234,759,680` bytes), `/` has **6.8 GiB** (`7,328,739,328` bytes), and `/home` has **3.6 GiB** (`3,902,689,280` bytes); `/` and `/home` are strictly off-limits for caches and build artifacts. (Initial pre-bootstrap table below used the 69 GB baseline.)
- **Upstream cost reference:** `rattle/antt/mathlib/GUIDE.md` (lines 311–314), `rattle/antt/mathlib/DETAILS.md` (lines 44–56), and `rattle/rattle/README.md` (lines 31, 66).

| Target / Artifact | Upstream Disk | Upstream Peak RAM | Upstream Time (ref. cores) | Fits in 69 GB Free? | Notes |
|---|---|---|---|---|---|
| Rattle compiler bootstrap (`./bootstrap.sh`) | ~10 GB | 32 GiB | 4–6 h (12 cores) | **Yes** | Currently running on 4TB (`rattle/rattle/build/`). |
| `tools/run.sh small` / `base` | < 1 GB | Low | < 1 min (16 cores) | **Yes** | Safe Phase 0A.1 smoke test. |
| `tools/run.sh library` (check `mathlib` + examples) | 9 GB | 13 GiB | 6 min (16 cores) | **Yes** | Fits with ~50 GB headroom after bootstrap. |
| `tools/run.sh grh` (full GRH closure) | 9 GB | 26 GiB | 10 min (16 cores) | **Yes (optional)** | Optional; clean `WORK` afterward. |
| `tools/run.sh mathlib` (full Mathlib translation) | 13 GB | 25 GiB | 12 min (16 cores) | **Yes (alone)** | Must clean `WORK` before running other targets. |
| `tools/run.sh client` (over `mathlib` library) | 19 GB | 25 GiB | 24 min (16 cores) | **Tight (alone)** | Fits alone after bootstrap (~40 GB remaining); must clean afterward. |
| `tools/run.sh held` (body/type diff vs Lean) | 26 GB | 25 GiB | 22 min (16 cores) | **Tight (alone)** | Cannot coexist with `client` or `mathlib` outputs on 69 GB. |
| Bazel `//mathlib:logic` (whole library) | 5 GB (+5 GB per child `rattle_logic`) | 13 GiB (9 GiB per child) | 5–8 min (8+ cores) | **Yes (pruned preferred)** | Prefer `reach.py` (~25% modules, 4 GiB RAM) to keep disk and RAM low. |
| Bazel `//mathlib:mathlib` | ~5+ GB | 11 GiB | 11 min | **Not needed** | Upstream `GUIDE.md` L314 notes no crate needs this target. |
| Full upstream Rattle test suite (`bazel test //...`) | **100 GB** | 32 GiB | 90 + 45 min (12 cores) | **NO — Cannot run** | Exceeds 69 GB free space; do **not** run `bazel test //...` on this disk. |

**Targets that CANNOT run on this 69 GB disk:**
1. **Upstream full Rattle test suite (`bazel test //...`):** requires up to **100 GB** of disk (exceeds 69 GB free).
2. **Concurrent uncleaned `held` (26 GB) + `client` (19 GB) + `mathlib` (13 GB) + bootstrap (~10 GB) + Bazel cache:** combined > 75 GB; heavy `run.sh` targets must be run one at a time and their `WORK` directories cleaned between runs.
3. **Multiple unpruned `rattle_logic` layers stacked on `//mathlib:logic`** without `reach.py` pruning and cache cleanup.
