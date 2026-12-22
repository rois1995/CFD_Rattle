# CFD_Rattle Development & Gate Process

**Objective (`PROPOSAL.md` §1):** *Verified Finite-Volume Scheme to Machine Code.*  
**Nearest Target:** Whole-program verified Burgers 1D executable (**Phase 0.5**).

## Roles
- **Owner:** Holds authority over owner-only decisions below; does not approve milestones by hand.
- **Implementation Agent:** Proposes, implements, verifies, and fixes rejected work.
- **Gate Reviewer (`scripts/review.sh`):** Automated read-only independent reviewer enforcing proposal and implementation gates using [`reviews/REVIEWER_PROMPT.md`](../reviews/REVIEWER_PROMPT.md).
- **External Reviewer:** Periodically audits completed samples and owns `reviews/REVIEWER_PROMPT.md`.

## Independence Rule
Every milestone record states the implementer's model family. `REVIEWER` must be the **other** family (`codex` vs. `claude`). Use the same family only if the other cannot start, and record that fact in the milestone record.

## Milestone Workflow (`reviews/<ID>.md`)
Each milestone uses one record file `reviews/<ID>.md` containing sections: **Implementer**, **Base SHA**, **Proposal**, **Frozen SHA**, **Evidence**, **Acceptance**.
1. Write the **Proposal** (with a fenced ` ```check ` block) and commit.
2. Run `REVIEWER=<other> scripts/review.sh <ID> proposal`. `VERDICT: ACCEPT` freezes the Proposal (record **Frozen SHA**).
3. Implement strictly inside the frozen scope. Any scope change restarts at step 1.
4. Write **Evidence**: exact commands, whole-program verdict, all axioms with the theorem that introduces each, tests, timings, and clean rebuild.
5. Run `REVIEWER=<other> scripts/review.sh <ID> implementation`. `VERDICT: ACCEPT` leads to the final replay below.
6. **Final replay:** New milestones' `check` blocks may use `scripts/verified_build.sh --warm`. After implementation `VERDICT: ACCEPT`, run `scripts/verified_build.sh` **without** `--warm` once for each target of the milestone, save the log to `reviews/<ID>.final-replay.log`, and commit it. A status in [`docs/BLOCKS.md`](BLOCKS.md) or [`docs/STATUS.md`](STATUS.md) may be raised **only** after the final replay passes. If the final replay fails, the acceptance is void: fix the issue and repeat the implementation gate.

- **On `REJECT`:** Fix the findings and re-run the gate (max 8 rounds per gate). Never argue with the reviewer in the record and never edit a reviewer output file—change the work.
- **Severity levels:** Findings are `BLOCKING` or `NOTE`. Only `BLOCKING` stops a gate. Fix each `NOTE` in the next commit, or answer it in one line in the record.
- **Proposal rule:** Claim only what the check block verifies or the code delivers. Describe upstream internals only as background, not as claims.
- **Anti-drift rule:** Every milestone must move at least one cell in [`docs/BLOCKS.md`](BLOCKS.md) forward. **Phase 0** and **Phase 0A** are the only approved exceptions.

## Owner-Only Decisions (Stop and Ask the Owner)
- Changes to the project objective (`PROPOSAL.md` §1) or axiom policy (`PROPOSAL.md` §4.5).
- Changes to the roadmap scope or host resource limits (2 cores, disk budget).
- Any edit to `scripts/review.sh`, `reviews/REVIEWER_PROMPT.md`, or `docs/PROCESS.md`.
- Any `ESCALATE TO OWNER` result (> 8 rounds on a gate).
