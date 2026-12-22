Date: 2026-12-22T13:54:26Z
Reviewer binary: /home/rausa/.local/bin/claude
Model: default (claude-poli)
SHA: c22802d874d23475b160469c8109f899b57a5dca
---
I reject this proposal. I read the documents you listed and the full diff from `4240114` to `c22802d`. I built nothing and changed nothing.

1. **The time step rule is impossible.** `reviews/GATE-TEST.md:16`
   - It asks for `0 < dt` and `dt < 0` together. No number can do that.
   - Any proof that uses this rule is empty. `PROPOSAL.md:207` forbids this.
   - **Fix:** Use `0 < dt` or `dt ≥ 0` (`docs/CORRESPONDENCE.md:9` uses `dt ≥ 0`). Or remove `dt` and `dx`, because the two flux formulas do not use them.

2. **The check commands cannot fail.** `reviews/GATE-TEST.md:25-26`
   - `|| true` hides an error, and `true` always passes. I ran the two lines and got exit code 0.
   - They do not look at any Burgers or Rusanov spec.
   - **Fix:** Give the exact `bazel build //...` command for the spec target. It must fail if a spec is missing or wrong. Remove `|| true` and the bare `true`.

3. **The CFL claim is not exact.** `reviews/GATE-TEST.md:22`
   - CFL is the limit on the time step size. The record gives no formula for it.
   - The claim is also too strong. A flat (constant) state stays flat for any `dt`, so breaking the limit does not always cause harm.
   - **Fix:** Write the exact limit and say "monotonicity is not guaranteed". Or move this item to the `ForwardEuler` milestone.

4. **The scope and the target cells do not match.** `reviews/GATE-TEST.md:10`, `:12-13`, `:20-21`
   - The scope names `scalar-f64` and the periodic mesh. The target cells are only `Exact-Real Spec` for `Burgers` and `Rusanov`.
   - The failure cases cover `f64` input checks and mesh spacing. No target cell covers these.
   - **Fix:** Limit the scope and failure cases to the exact-real flux specs. Or add the missing cells from `docs/BLOCKS.md:33` and `:37`, with target statuses.

5. **The record does not say what it will deliver.** `reviews/GATE-TEST.md:15`
   - It gives formulas only. It names no spec file and no property to state or prove.
   - The implementation gate then has no exact promise to check.
   - **Fix:** Name the spec files and definitions. State each property, such as `h(u, u) = F(u)` for all real `u` (`face_self` in `docs/CORRESPONDENCE.md:8`). Say if each one is only stated or also proved.

**These items pass:**
- The phase is in the roadmap (`PROPOSAL.md:157`).
- The cells and target status are named.
- The record adds no floor, clipping, or fallback.
- I found no owner-only decision.

**What to do now:** Fix the five items in `reviews/GATE-TEST.md` and commit. Then run the proposal gate again. The first review also reported items 1 to 3, and the record still has them. The limit is 3 rounds.

VERDICT: REJECT
