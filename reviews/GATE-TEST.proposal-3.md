Date: 2026-12-22T16:58:03Z
Reviewer binary: /home/rausa/.local/bin/claude
Model: opus
SHA: 1f1f7c3ebde5d15d03ce84ea081e5c857bdef487
---
I reject this proposal. I read the documents you listed and the full diff from `4240114` to `1f1f7c3`. I did not build, run the check commands, or change files.

**Blocking findings**

1. **The time step rule is impossible.** `reviews/GATE-TEST.md:16`
   - It asks for `0 < dt` and `dt < 0` together. No number can do that.
   - Any proof that uses this rule is empty ("vacuous"). `PROPOSAL.md:207` forbids this.
   - **Fix:** Remove `dt` and `dx`, because the two flux formulas do not use them. If you keep them, use `dt ≥ 0` and `dx > 0`, as in `docs/CORRESPONDENCE.md:9`.

2. **The check commands cannot find a defect.** `reviews/GATE-TEST.md:25-26`
   - `|| true` hides an error. `true` always passes.
   - The commands do not look at a Burgers or Rusanov spec. They pass even if no spec exists.
   - **Fix:** Give the exact build command for the spec target. It must fail if a spec is missing or wrong. Remove `|| true` and `true`.

3. **The CFL claim is not exact.** `reviews/GATE-TEST.md:22`
   - CFL is the limit on the time step size. The record gives no formula for it.
   - The claim is too strong. A constant state stays constant for any `dt`.
   - **Fix:** Write the exact limit and say "monotonicity is not guaranteed". Or move this item to the `ForwardEuler` milestone.

4. **The scope does not match the target cells.** `reviews/GATE-TEST.md:10`, `:12-13`, `:20-21`
   - The scope names `scalar-f64` and the periodic mesh. The target cells are only the `Exact-Real Spec` cells for `Burgers` and `Rusanov`.
   - Two failure cases are about `f64` input and mesh spacing. No target cell covers them.
   - **Fix:** Limit the scope and failure cases to the exact-real flux specs. Or add the cells at `docs/BLOCKS.md:33` and `:37`, with target statuses.

5. **The record promises no exact result.** `reviews/GATE-TEST.md:15`
   - It gives formulas only. It names no spec file, and no property to state or prove.
   - The implementation gate then has no promise to check.
   - **Fix:** Name the spec files and definitions. State each property, such as `h(u, u) = F(u)` for all real `u` (`face_self`, `docs/CORRESPONDENCE.md:8`). Say if each property is only stated or also proved.

6. **The diff changes an owner-only file.** `scripts/review.sh:78`, `:125-154`, and `reviews/GATE-TEST.md:7`, `:18`
   - Commit `1f1f7c3` edits `scripts/review.sh`. Only the owner can approve that (`docs/PROCESS.md:29`).
   - The record says that no owner-only decision is necessary. It does not mention this edit. I could not confirm that the owner approved it.
   - With this Base SHA, the implementation gate must also fail, because its diff includes `scripts/review.sh`.
   - **Fix:** Record the owner's approval of the edit. Then set the Base SHA to `1f1f7c3` or later.

**These items pass**
- Phase 0.5 is in the roadmap (`PROPOSAL.md:157`).
- The record names the target cells and the target status.
- The record adds no floor, clipping, or fallback.

**What to do now**
- Findings 1 to 5 were in the round 2 review. The record still has them.
- This is round 3, and the limit is 3 rounds (`docs/PROCESS.md:23`). Stop and ask the owner before you run this gate again (`docs/PROCESS.md:30`).

VERDICT: REJECT
