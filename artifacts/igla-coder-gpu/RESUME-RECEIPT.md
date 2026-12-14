# Native fresh-process resume receipt (pilot_train_loop + pilot_train_step)

Date: 2026-11-04. Scope: the 16-dim pilot fixture (N_S=16, N_W=256), 3 steps,
512K tokens/step budget accounting. NOT the 25m engine, NOT the task benchmark,
NOT model quality.

## 1. Toolchain (experimental dependency, explicit)

```
compiler_base_commit:        766ad40d57  (gen-c-fix worktree, branch lane/gen-c-lowering)
compiler_dirty_diff:         PRESENT (bootstrap/src/compiler.rs, uncommitted)
compiler.rs sha256:          8e7adafd28a2fb132f642955623ab3ac8c3a4901c969dfba7651829dc16444a6
t27c binary sha256:          bbe30d00abeb9291d1dcaccc398c540ead8986ba21419d1c899aef12319efcf1
t27c path:                   /Users/playra/t27/.claude/worktrees/gen-c-fix/target/debug/t27c
experimental_compiler_dependency: YES
compiler_dirty_diff:           SAVED -- native_resume/compiler_dirty_diff.patch
                               (117 lines, sha256 0ef571c88115fca58dc2ae26513f22cb94aebbf7fbe14c525c7b892862903ecd;
                               apply on top of 766ad40d57 to reproduce this build)
```

Reproduction requires this exact t27c build. The diff carries the explicit-length
enabling fixes (sized-array .len lowering, builtin lowering, C-keyword mangling).
No new .rs edits were made for this receipt; the diff is isolated in the worktree
and is NOT committed.

## 2. Generation and build commands (exact)

```
t27c gen-c /Users/playra/t27/specs/igla/coder/pilot_train_step.t27 > train_step.c   # exit 0
t27c gen-c /Users/playra/t27/specs/igla/coder/pilot_train_loop.t27 > train_loop.c   # exit 0
cc -std=c11 -O2 -o loop_resume_test train_loop.c loop_resume_driver.c -lm           # exit 0, 0 errors
cc -std=c11 -O2 -o resume_test      train_step.c resume_driver.c      -lm           # exit 0, 0 errors
```

Generated C sha256:
- train_loop.c  3e0875e021b4a2a21ae9326454c56fedc8a5751f883a88885ace7ad999f5c2e6
- train_step.c  9942bbba37fedc4577ae7d525a17227272227eba0f3c83cf5799e70df1746401

## 3. Objective function (explicit definition)

The "loss" is NOT MSE and NOT a language-model loss. It is the auxiliary
upstream-gradient objective of the pilot_r0a_bwd fixture:

```
L = sum_{j=0..15} dy[j] * y[j],   dy[i] = 0.1 * (i % 7 - 3)
```

where y is the BitLinear forward output. It is deterministic (no RNG), can be
negative, and its role is to exercise forward->backward->AdamW->requantize, not
to measure generation quality. Negative values are expected, not an error.
Matching values prove reproducibility of this quantity, not training quality.

## 4. Comparison criterion

Bit-exact via `memcmp` on raw bytes (2048 bytes per array), NOT numeric
tolerance. Loss equality is exact `==` on doubles. See `check_bytes()` in
loop_resume_driver.c.

## 5. Three-run experiment through the REAL train_loop

Driver: loop_resume_driver.c. Log: loop_resume_run.log. Exit code: 0. 14/14 checks PASS.

- Run A: `train_loop(w,m,v, step_in=0, budget=3*524288)` -> step=3, tokens=1572864,
  losses [-0.051260742754238232, -0.088534803312225338, -0.16305170301249927].
  Stop reason: STEPS_TOTAL reached (3), budget not exhausted.
- Run B: `train_loop(w,m,v, step_in=0, budget=2*524288)` -> step=2, tokens=1048576.
  `save_state(step=2)` -> /tmp/loop_checkpoint.bin (6160 bytes,
  sha256 982a0d2079fcb9ac814a631f6ac6f0113bf6a549d22d3193d834a2dfb96c5a0a).
- Run C: fresh buffers (poisoned 99.0) -> disk read -> `load_state` -> step==2 ->
  `train_loop(w,m,v, step_in=2, budget=3*524288)` -> step=3, tokens=1572864.
  Run-relative losses: [step-3 loss] at index 0 = -0.16305170301249927 == lossesA[2].

Comparisons (memcmp, bit-exact): w 2048B, m 2048B, v 2048B -- all match.
step: 3 == 3. token counter: 1572864 == 1572864.
`tokens_used == step * TOKENS_PER_STEP` holds on BOTH sides (A and C).

LR sequence (recomputed per step from restored step, lr0=1e-3, linear decay):
0.001, 0.000666666667, 0.000333333333. Resume does NOT restart the schedule:
Run C's single step used lr_at(2, 3) = 0.000333333333.

## 6. Negative checks (all PASS)

Codec scope: these checks apply to the EXACT codec of this receipt -- TR16
layout as implemented in `specs/igla/coder/pilot_train_step.t27`
(`save_state`/`load_state`): 6160-byte buffer, magic "TR16", little-endian,
plain byte-sum u64 checksum at CKPT_OFF_SUM. They do NOT certify any other
checkpoint format, codec, or checksum mechanism.

- Corrupted checkpoint (byte 100 XOR 0xFF) -> load_state returns false.
- Short buffer (6159 of 6160 bytes) -> load_state returns false.
- Resume at step 2 with budget = 1 batch: pre-step check
  (1048576 + 524288 <= 524288) is false -> 0 new steps; out_tokens reports the
  preserved total 1048576, not a reset to 0.

## 7. Step-level resume (previous receipt, unchanged)

Driver: step_resume_driver.c. Log: step_resume_run.log. Exit 0, 0 failures.
Same toolchain, same criterion (memcmp via check_arrays; exact == for losses).

## 8. State reconstruction conditions (contract)

`tokens_used = step * TOKENS_PER_STEP` is valid ONLY under these conditions,
which load_state/config must preserve:
1. TOKENS_PER_STEP is constant across the whole run and the resume (512K here).
2. step is restored from the checkpoint (it is; verified step==2 after load).
3. LR parameters (lr0=LR const, decay law, STEPS_TOTAL) are compile-time consts
   of the spec, identical in both processes. If a future variant makes lr0 or
   max_steps runtime-configurable, they MUST be saved into the checkpoint or
   verified against it at load; today they are constants, so mismatch is
   impossible by construction, and this is stated as the current guarantee.

Overflow guard: the pre-step check compares `tokens_used + TOKENS_PER_STEP <=
max_tokens` in usize; tokens_used only ever equals step*524288 with step <= 3,
far from overflow. A saturating form is unnecessary at this scale but the
condition ordering (add-then-compare) is the documented contract.

## 9. Pointer warnings (typed, not waved away)

`warning: incompatible pointer types passing 'double (*)[256]' to parameter of
type 'double *'` -- ~280 occurrences. Cause: a t27 slice parameter `w: []f64`
lowers to C `double*`, but call sites pass `&W16` / `&buf` where W16/buf are
C arrays `double[N]`; `&arr` has type `double(*)[N]`, which decays to `double*`
only implicitly. The values are correct (element type and layout match; only the address-of-array vs pointer-to-first-element
spelling differs. The honest claim is: EXECUTED CASES PRODUCED EXPECTED RESULTS
(bit-exact on the arrays and losses compared above). This does NOT certify the
C emitter's pointer handling in general -- a full certification would need a
systematic audit of all call sites and is compiler backlog, not this lane. Typical
sites: `bitlinear16(&a, w, ...)` (a is `double[16]`), `ste_bwd(&xq, &lvl, ...)`,
`adamw_step(w, &dw, ...)` (dw is `double[256]`), `save_state(&w, ..., &buf, ...)`.
Not hand-fixed in generated C (L2). Proper fix belongs in gen-c's call-site
emission (emit `w` not `&w` for array-typed arguments to slice parameters) --
filed as compiler backlog, NOT expanded in this lane.

## 10. Spec defect found and fixed during this run

`train_loop` recorded per-step losses into a LOCAL array and never wrote its
`out_losses` parameter -- callers saw uninitialized memory. Fixed in
specs/igla/coder/pilot_train_loop.t27 (copy li entries to out_losses before
return). t27b suite re-run after the fix: 10/10 PASS. This is why Run A's
losses printed garbage in the first native attempt.

## 11. Honest scope statement

```
native_train_step_resume:        PASS (evidence above)
checkpoint_corruption_checks:    PASS
native_train_loop_execution:     PASS (3-run, real train_loop, 14/14)
fresh_process_resume:            DEMONSTRATED (memcmp bit-exact)
overall:                         PILOT_LOOP_NATIVE_RESUME_PASS
```

Still NOT covered by this receipt (separate checks, not implied):
25m engine, data pack, task benchmark, model quality, multi-step LR schedules
beyond linear decay, partial-batch training, GPU path.
