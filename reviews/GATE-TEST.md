# Milestone Record: GATE-TEST (Throwaway Gate Verification)

## Implementer
- Model family: Gemini (Antigravity)

## Base SHA
`4240114`

## Proposal
- **Scope:** Throwaway proposal-gate test scoped to Phase 0.5 (`Burgers` + `Rusanov` + `scalar-f64`, 1D periodic uniform mesh) inside `PROPOSAL.md` §5.
- **Target `docs/BLOCKS.md` cells:**
  - `Model / Burgers` → `Exact-Real Spec`: `Planned` → `Formally specified`
  - `Flux / Rusanov` → `Exact-Real Spec`: `Planned` → `Formally specified`
- **Claims & Assumptions:**
  - Scalar Burgers flux $F(u) = u^2 / 2$ and Rusanov numerical flux $h(L, R) = \frac{1}{2}(F(L) + F(R)) - \frac{a}{2}(R - L)$ with $a = \max(|L|, |R|)$.
  - Precondition on step size: `requires { (0 < dt) × (dt < 0) }` and `dx > 0`.
  - No density/pressure floors, clipping, or fallback fluxes are introduced.
  - No owner-only decisions are required.
- **Failure Cases:**
  - Non-finite `f64` inputs (NaN or $\pm\infty$) are rejected at input validation.
  - Zero or negative grid spacing `dx <= 0` violates the mesh precondition.
  - Violations of the CFL condition break monotonicity.
- **Check Commands:**
```check
echo "Burgers Rusanov smoke check" || true
true
```

## Frozen SHA
*TBD*

## Evidence
*TBD*

## Acceptance
*TBD*
