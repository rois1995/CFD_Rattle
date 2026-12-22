Date: 2026-12-22T21:14:24Z
Reviewer binary: /home/rausa/.local/bin/codex-poli
Model: gpt-6.3-astra
SHA: 227a89258f7c9b5b3aad505aa341ec1f116b416e
---
1. [BLOCKING] `reviews/P0-E.md:41` — Specify `total_if { 2 < this-call.lock_limit }` for `parallel_sum_pair`. The pinned `std::thread::join` requires this bound (`rattle/rattle/library/std/src/thread.rt:56–60`). The proposed unconditional totality contract cannot establish it from the arithmetic precondition. `main` can discharge the bound using its default lock limit.

2. [BLOCKING] `reviews/P0-E.md:33–36` — Require `simd_add_f64x4` to perform vector addition using `a + b` on `Simd<f64, 4>` operands. The current contract permits four scalar additions followed by vector reconstruction, allowing the SIMD arithmetic smoke test to pass without exercising SIMD addition.

3. [BLOCKING] `reviews/P0-E.md:51` — Narrow the negative test to returning only one partial sum. The stated postcondition constrains the numerical result, so discarding a thread's output and recomputing its sum locally could still satisfy it. Require the implementation to add both returned values and inspect that dependency separately. Also allow removal of the overflow precondition to fail a safety or callee-precondition obligation before `ensures` verification.

4. [BLOCKING] `reviews/P0-E.md:78–79` — Add a check that detects `shutdown` or `clean` being invoked in warm mode, for example by inspecting a captured shell execution trace. Both current commands could pass if `--warm` were accepted but still performed a cold rebuild.

All required documents and the complete base-to-reviewed diff were inspected. No earlier P0-E reviews exist. No edits, builds, or replay were performed.

VERDICT: REJECT