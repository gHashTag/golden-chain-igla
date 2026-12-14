# GPU-B: connecting the real data pack and target objective to the accepted loop

Date: 2026-11-04. Basis: `PILOT_LOOP_NATIVE_RESUME_PASS`
(native_resume/RESUME-RECEIPT.md, diff 0ef571c8..., drivers + generated C in
native_resume/). Budget: local execution, CPU, no new GPU spend.

## Principle

Not a new loop and not another mini-vertical: the accepted control contour of
`pilot_train_loop` (pre-step budget check, LR from restored step, TR16/TR17
checkpoint, stop by token counter) stays as the accepted mechanics. What gets
connected are engine layers 2-5: the real DATA/PACK, the batch loader, the
full forward of the target architecture (reduced), and next-token
cross-entropy.

## Layer-by-layer plan

### Layer 2 - DATA/PACK (exists, contract pinned here)

`data_v04pack/`: 10,006,351 train + 1,018,134 val tokens, vocab 256
byte-identity, streams `train/tasks.bin` / `val/tasks.bin`, u16, 0x00 is the
document separator. Element contract: token == byte; target = next token of
the same stream; a 0x00 target position is masked OUT of loss and denominator
(same rule as train.py evaluate: special-token targets excluded). Manifest:
data_v04pack/manifest.json, token_accounting. Previously fixture -- now these
bytes.

### Layer 3 - Batch loader (new spec)

`specs/igla/coder/engine_batch.t27` (IMPLEMENTED: 4/4 t27b PASS; native
gen-c -> cc -> `-DT27_TEST_MAIN` executable: 4/4 PASS, 0 cc errors).

Loader contract (pinned):
- Pairs returned at the end of the pack: `filled = min(T, n_tok - off - 1)`;
  `off = n_tok - 1` -> 0 pairs; `off >= n_tok` -> 0 pairs (empty remainder).
- `off` advance is the CALLER's job (pure function): advance by `filled`.
- Bounds: reads stay strictly inside `[off, n_tok)`; no index >= n_tok is
  ever touched (guaranteed by the `avail` computation).
- Returns `filled` pairs; of those, `count_valid(mask, filled)` have `mask=1`.
- 0x00 separator: `token_bytes.npy` maps token 0 to `b''` (undefined byte) and
  train.py treats token_bytes==0 as the document separator excluded from loss
  and byte count -- the special meaning is part of the DATA contract, not just
  train.py compatibility. Measured on the v0.4 pack: FULL train (10,006,351)
  and val (1,018,134) streams contain ZERO 0x00 tokens (max token 126), so the
  mask rule is currently inert but enforced for contract compatibility.
- The mask excludes a position from the OBJECTIVE only; whether attention may
  carry context across a separator is a FORWARD/attention rule (layer 4), not
  decided by this mask.

### Layer 4 - Model/Forward (new spec, reduced target architecture)

`specs/igla/coder/engine_forward.t27`. Reuses the verified kernels (rmsnorm,
BitLinear, STE quantization -- pilot_train_step pattern), generalized from
N_S=16 to configurable sizes via pub consts:

```
REDUCED: d_model=48, n_heads=4 (head_dim=12), n_blocks=2, seq_len=64, vocab=256
```

One forward step: wte lookup (row of 256x48) -> per block: rmsnorm -> causal
attention (scale 1/sqrt(head_dim), -inf mask on future positions) -> o
projection -> residual add -> rmsnorm -> MLP (BitLinear gate/up/down, hidden
4*d=192; activation = the one in the target runner train.py / model.py --
exact match verified against the python reference) -> residual add -> final
rmsnorm -> LM head (tied, wte transpose) -> logits [T,256].

Tests: logits_finite, causal_mask_blocks_future (logits[t] independent of
x[t+1..]: permuting the tail does not change the prefix), shapes_consistent.

### Layer 5 - Objective (new spec)

`specs/igla/coder/engine_objective.t27` (IMPLEMENTED: 9/9 t27b PASS; native
`cc -include math.h` build -> driver 13/13 PASS, exit 0; same fixtures both
paths):
- `ce_loss(logits, targets, mask, n, outs...) -> status` -- stable log-softmax
  per position: `l_i = a_i + ln(sum_j exp(z_ij - a_i)) - z_{i,t_i}`,
  `a_i = max_j z_ij` (no tiny-probability-then-log).
- Result contract: loss_sum_nats, valid_target_count, loss_mean_nats, status
  (CE_OK | CE_NO_VALID_TARGETS | CE_TARGET_OUT_OF_VOCAB | CE_BUF_SMALL).
  Zero valid targets -> explicit NO_VALID_TARGETS status; a zero loss is never
  reported as a successful step. Masked positions contribute NOTHING to sum,
  normalization, or gradient (gradient rows written exactly 0.0). Targets are
  validated only where counted (mask==1); out-of-vocab counted target ->
  explicit refusal.
- `ce_grad`: dL/dz_ij = (m_i / N_valid) * (p_ij - [j == t_i]), mean reduction,
  no weights / label smoothing. Verified against central FD of the mean loss
  at a non-target AND the target logit (FD_H=1e-5, FD_TOL=1e-9), plus the
  softmax property (row gradient sums to zero) and the one-hot structure.
- `bpb(loss_sum_nats, counted_bytes) = sum / (ln2 * counted_bytes)` --
  counted BYTES, not tokens by assumption. Only under byte-identity (1 counted
  target == 1 source byte) does it equal mean/ln2; the premise is pinned by
  `bpb_identity_premise` (exact equality in the 1-byte case, strict
  inequality for a 2-byte counterexample).
- "12 digits" is pinned as CE_TOL = 1e-12 ABSOLUTE on hand fixtures of
  O(1)..O(10) values (closed forms: uniform -> 8*ln2; {ln3, 0...} -> ln(86)),
  not print-matching.
- TOOLCHAIN GAP (filed, no .rs edit in this lane): gen-c's LIBM list is
  [sqrt, floor, round]; exp/log are not detected, so `#include <math.h>` is
  not emitted and the raw gen-c output has 2 implicit-declaration errors.
  Native build carries the dependency EXPLICITLY in the command:
  `cc -std=c11 -O2 -include math.h engine_objective.c <driver>.c -lm`.
  t27b runs exp/log natively (probe: exp/log round-trip holds to 1e-12).

### Layer 6 - Backward (new spec, largest new volume)

`specs/igla/coder/engine_backward.t27`:
- dL/dlogits = (softmax - onehot)/n_valid over valid positions;
- chain: LM head -> final rmsnorm -> blocks in reverse: MLP backward (through
  STE: dw via levels, dxn -- ste_bwd pattern), rmsnorm backward (d gamma, d x),
  attention backward (dWq/Wk/Wv/Wo, dx with causal mask), residual adds;
- embedding backward: dwte[byte] += dx (accumulate over positions).
- Derivative verification: central FD per parameter group on a fixed mini-batch
  of REAL data_v04pack tokens: (a) a wte row, (b) a block-0 Wq row, (c) an MLP
  down-proj row, (d) block-0 gamma. Tolerance of FD_TOL=1e-9 class (the
  verified true_x_spike_bwd FD pattern).
  Tests: fd_wte_row, fd_attn_row, fd_mlp_row, fd_gamma.

### Layer 7 - Optimizer (reused)

`adamw_step` + `requant16`/STE from pilot_train_step -- already verified
(python goldens, 15/15). No changes.

### Layer 8 - Driver/Train loop (extends the accepted contour)

`specs/igla/coder/engine_train_loop.t27` -- the same control contour accepted
in pilot_train_loop (pre-step check `tokens_used + cost <= budget`, LR from
restored step, stop by STEPS/budget), but the step function is engine
forward+CE+backward+AdamW on a real window. tokens_used counts REAL window
tokens (n_valid instead of the constant 524288 -- a truncated document tail
honestly shrinks the counter).

### Layer 9 - Checkpoint/Resume (TR17)

Extension of the TR16 pattern: magic "TR17", fields step, tokens_used,
loader_offset, config_hash (d_model, n_blocks, seq_len, vocab -- byte-sum),
then w/m/v. `load_state` refuses on: corrupted byte, short buffer, config_hash
mismatch (incompatible configuration -- an explicitly tested refusal, not a
silent load). Checks repeat the accepted TR16 protocol (corruption, truncation,
resume bit-exact).

### Layer 10 - Eval

`engine_eval`: bpb on the first N (e.g. 65,536) tokens of val/tasks.bin with
the same forward, before and after the run; separate pass, train state
untouched.

### GATES (cross-cutting)

Token budget, max_steps, eval_every, stop reason in out-params -- as in the
accepted loop; spec hashes and toolchain in the run receipt.

## Minimal local execution (smoke, acceptance criteria)

1. gen-c -> cc -> executable with 0 errors (explicit lengths; warnings typed
   separately, not waved away).
2. 3-5 steps on REAL train/tasks.bin tokens: loss finite, bpb finite or
   decreasing (smoke = correctness, not convergence).
3. A/B/C as in the accepted protocol: continuous K+M vs K->checkpoint->exit->
   load->M; memcmp bit-exact w/m/v/step/tokens/loader_offset; LR continues.
4. Refusals: corrupted byte, short buffer, foreign config_hash -> load_state
   false.
5. FD checks of 4 gradient groups -- PASS.
6. Eval bpb before/after printed by a separate pass.

## Differences from the full 25m engine (explicit list)

| # | Smoke configuration | Full 25m |
|---|---|---|
| 1 | d_model 48, 2 blocks, seq_len 64, ~68K params | 384, 8 blocks, 2048, 12,687,744 |
| 2 | f64 compute (pilot pattern) | performance-oriented path |
| 3 | 1 tasks stream, sequential loader, no shuffle | multi-stream, interleaving/shuffle, warmup+decay |
| 4 | LR: linear decay from the accepted law | train.py scheduler |
| 5 | tasks.bin read is host plumbing in the C driver; spec receives buffers | full data pipeline |
| 6 | ~5 smoke steps: correctness (resume, FD, finiteness) | training to a metric |
| 7 | CPU | CPU/GPU |
| 8 | TR17 codec for 68K params | production codec |

This smoke does NOT prove: model quality, comparability with the GPU pilot,
convergence on the full corpus, performance.

## Implementation order (next ticks, one layer per tick)

1. engine_batch.t27 (+ tests, gen-c) -- DONE (4/4 t27b, 4/4 native)
2. engine_objective.t27 (+ hand fixture, tests, gradient FD) -- DONE
   (9/9 t27b, 13/13 native; `-include math.h` dependency documented)
3. engine_forward.t27 (+ causal-mask test) -- DONE
   (6/6 t27b, 17/17 native; numpy-reference goldens at SEQ_TOL=1e-12; precise
   causal boundary k=2: rows 0..1 bit-identical, row 2 changes; REAL pack
   tokens [47,47,32,83] forward + CE link; finding: gen-c SPLICES used specs
   into one self-contained C -- link engine_forward.c + driver ONLY, adding
   engine_objective.c duplicates symbols)
4. engine_backward.t27 (+ FD tests -- largest tick)
5. engine_train_loop.t27 + TR17 checkpoint
6. smoke A/B/C run on real tokens + eval bpb
7. run receipt in the same format (toolchain, hashes, memcmp criterion)

## State at plan time

| Layer | Status |
|---|---|
| 2 DATA/PACK | exists (data_v04pack); 0x00 rule contract-pinned, measured inert (0 separators in both full streams) |
| 3 Batch loader | IMPLEMENTED (4/4 t27b, 4/4 native); boundary contract pinned |
| 4 Forward (reduced) | IMPLEMENTED_REPORTED (7/7 t27b, 17/17 native, numpy goldens). COVERAGE HONESTY: what exists = two-runner agreement (t27b + generated C) on 5 anchors + structural tests (causal bit-exactness, CE link, boundaries). FULL-ARRAY element-wise logits parity against an INDEPENDENT implementation (python retired; .t27 differential variant not yet written) is an OPEN item -- two-runner agreement is NOT an independent algorithm verification |
| 5 Objective CE + grad | IMPLEMENTED_REPORTED (OBJECTIVE-RECEIPT.md); libm gap carried explicitly |
| 6 Backward + FD | plan -> implementation (largest volume) |
| 7 Optimizer | reused, verified |
| 8 Loop contour | accepted (PILOT_LOOP_NATIVE_RESUME_PASS), being extended |
| 9 Checkpoint TR17 | plan -> implementation |
| 10 Eval bpb | plan -> implementation |
