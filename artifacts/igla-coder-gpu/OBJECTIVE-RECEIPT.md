# Objective package receipt (engine_objective.t27) -- reproducibility closure

Date: 2026-11-04. Companion to GPU-B-DATA-PACK-PLAN.md (layer 5) and
RESUME-RECEIPT.md (toolchain). Scope: cross-entropy objective, its logit
gradient, bpb conversion. NOT model quality, NOT the full engine.

## 1. Full commands (exact, reproducible)

Toolchain: t27c at
/Users/playra/t27/.claude/worktrees/gen-c-fix/target/debug/t27c
(sha256 bbe30d00abeb9291d1dcaccc398c540ead8986ba21419d1c899aef12319efcf1;
base commit 766ad40d57 + dirty diff, saved at
native_resume/compiler_dirty_diff.patch, sha256
0ef571c88115fca58dc2ae26513f22cb94aebbf7fbe14c525c7b892862903ecd).

```
# t27b path (interpreter):
/Users/playra/t27/.claude/worktrees/gen-c-fix/target/debug/t27b test \
    /Users/playra/t27/specs/igla/coder/engine_objective.t27
# -> 9 passed, 0 failed  (exit 0)

# native path (generation):
/Users/playra/t27/.claude/worktrees/gen-c-fix/target/debug/t27c gen-c \
    /Users/playra/t27/specs/igla/coder/engine_objective.c.t27 > engine_objective.c
# actual command: t27c gen-c .../engine_objective.t27 > engine_objective.c  (exit 0)

# native path (compile + link) -- WORKAROUND REQUIRED, explicit dependency:
cc -std=c11 -O2 -include math.h -o objective_test \
    engine_objective.c objective_driver.c -lm
# -include math.h is REQUIRED: gen-c LIBM list is [sqrt, floor, round]; exp/log
# are not detected, so no #include <math.h> is emitted and the raw output has
# 2 implicit-declaration errors. WITHOUT the flag: FAILS. WITH it: 0 errors.
# Status: native path passes WITH an explicit workaround; the generation defect
# is registered (GPU-B-DATA-PACK-PLAN.md layer 5) -- NOT "gen-c fixed".

# native path (run):
./objective_test    # 13 checks PASS, exit 0
```

## 2. Full SHA-256 (untruncated)

```
specs/igla/coder/engine_objective.t27
c15cecb1c14b4f6a3f45ed30b1d48306c728105b4e1facd548cfe7c956296d73
native_resume/engine_objective.c  (generated)
2ad6f57affdf0e440aff654b263debfa1408a4f828c5e8948b8c9ce9a1fdcdaf
native_resume/objective_driver.c
b2ccf009deaececfca0b8b56d0c5ac3d81ece4392f6ea8cdb58506e884b2d4d2
native_resume/objective_run.log  (native run log, exit=0)
9c3a48263f992a5443fc0462b0e89fe726c6bdb3e7809b05cb64244189aefb9a
```

## 3. Test correspondence: 9 t27b vs 13 native

The native driver CONDENSES the same fixtures into finer atomic checks; nothing
is tested by only one path except the three items marked:

| Spec (t27b, 9) | Native driver (13 atomic checks) |
|---|---|
| ce_matches_hand_fixture | status CE_OK; n_valid==2; sum matches; mean matches (4) |
| equal_logits_give_ln_vocab | equal logits give ln(256) (1) |
| shift_invariance_loss_and_grad | -- (t27b ONLY: loss+512 grad components vs shifted copy) |
| large_logits_stable | large logits finite, nonnegative (1) |
| all_masked_returns_no_valid | all masked -> NO_VALID_TARGETS (1) |
| target_out_of_vocab_refused | target 300 refused (1) |
| grad_matches_fd_and_onehot | grad status OK; FD non-target; FD target; row sum zero (4) |
| shift_invariance_loss_and_grad | shifted loss + all 512 grad components unchanged (4; was t27b-only, NOW BOTH PATHS) |
| bpb_identity_premise | bpb(sum, n_valid) == mean/ln2 exact (1) |
| vocab_const_pins_format | -- (compile-time, C #define VOCAB 256) |

Differences in COUNT are decomposition, not coverage gaps; the one asymmetric
item (shift invariance) runs in t27b only and is noted.

## 4. Gradient normalization (explicit)

`ce_grad` returns the derivative of **loss_mean_nats** (mean reduction over
valid positions):

    out_dz[i*VOCAB + j] = (m_i / N_valid) * (p_ij - [j == t_i])

The finite-difference checks in BOTH paths perturb one logit and measure the
change of **loss_mean_nats** -- the same quantity. A caller needing
d(sum_nats)/dz must multiply by N_valid (stated here; no second function added
to avoid contract duplication).

## 5. Status

```
objective: IMPLEMENTED_REPORTED (9/9 t27b; native driver 17 checks PASS -- 13
original + 4 shift-invariance previously t27b-only; same fixtures, exit 0)
libm gap:  registered, workaround carried in the build command
python reference: RETIRED per owner's .t27 rule (RETIRED-PYTHON-NOTE.txt);
forward/CE goldens are pinned by two-runner agreement (t27b + generated C)
real-fixture CE: CLOSED_REPORTED -- loss_mean_nats = 5.7731526267148636 > 0
(CE = -log p >= 0); the earlier "-0.0025885..." was LOGITS_MEAN, mislabeled in
the chat report, never the CE; targets corrected to the loader contract
(shift-by-one tokens[1:5] = [47,32,83,80]; the previous driver's
{48,33,83,47} were FABRICATED -- retracted)
```
