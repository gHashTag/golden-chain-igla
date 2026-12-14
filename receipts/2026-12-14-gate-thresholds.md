# Pre-declared gate thresholds (written BEFORE any s4/threads run runs)

Owner instruction 2026-12-14: the eval tolerance was never calibrated by observed spread;
for the s4 gate a numeric threshold must be in this receipt BEFORE the run, not after.

## Eval determinism note
The full eval (19,683 fixed windows) is a single-threaded f64 forward pass over fixed
weights/windows. Repeat matched at PRINTED PRECISION (4 decimals) while block B training
was running concurrently (2 train_hslm processes on 8 cores — load was present). The
trainer exposes no raw f64/hex/full-precision output, so bit-level identity is NOT proven;
the honest claim is "matched at printed precision", not "bit-for-bit".

### Determinism verification (repeat eval on 10000)
- Repeat eval 2026-12-14 on ckpt_10000, SAME old binary (sha 78dabff1…), same cfg
  (eval-only, 19,683 windows), log `receipts/fulleval_10000_repeat.log`.
- RESULT: the repeat printed identical metrics — valid_loss 3.2148 / valid_ppl 24.90 /
  valid_full_loss 3.2247 / valid_full_ppl 25.15 — same as the first eval, at the printed
  precision (all four, 4 decimals). It ran CONCURRENTLY with block B (load present) and
  still matched at printed precision.
- The ±0.005 s4 figure is a CHOSEN margin (same scale as GATE-RULES), not a measured
  quantity; the measured repeat-eval noise at printed precision is 0. Bit-level
  determinism is not proven (no raw f64 output). If a future gate shows a difference,
  the gate switches to paired evals (s2 and s4 each run twice) instead.

## s4 gate (13000→13500, int8 matmuls)
- Reference: s2 run 13000→13500, full eval at 13500 (valid_loss, full_loss) AND at 13000
  (the starting point, so the improvement is measurable).
- Treatment: s4 run 13000→13500, full eval at 13500 (same protocol).
- ADOPT iff ALL hold:
  (a) reference learns: s2 valid_loss(13500) < s2 valid_loss(13000) (the segment actually trains);
  (b) |Δ valid_loss| <= 0.005 AND |Δ full_loss| <= 0.005 relative to the s2 13500 eval
      (no worsening beyond tolerance);
  (c) s4 itself learns: with both runs starting from the SAME 13000 checkpoint (sha256
      recorded in the gate log; the shared 13000 eval is V0), require
      V0 − V4_13500 >= ε, where ε is a pre-declared minimum s4 progress on this segment
      (default ε = 0.5 × (V0 − V2_13500), i.e. half of the s2 progress). This rejects an
      s4 that learned nothing — the earlier (c) simplified to V4_13500 <= V2_13500 + 0.005
      (only the one-sided half of (b)) and did not test s4's own progress;
  (c2) same start: s2 and s4 must both resume from the identical 13000 checkpoint
      (sha256 recorded); if the starting checkpoints differ, the run is void and redone.
      With a shared start and printed-precision-deterministic eval, V4_13000 == V2_13000 == V0;
  (d) the 500-step train-loss curve stays within the s2 run's observed band (no divergence);
  (e) no NaN/inf, clean completion (rc 0, io_fail 0).
- The 0.005 figures are a CHOSEN margin (same scale as GATE-RULES), not measured; the
  measured repeat-eval noise is 0 at printed precision (see determinism section). If the
  s2 reference is re-run and differs, re-declare before s4.
- ε timing: ε is fixed as a NUMBER (with a commit timestamp in this receipt) BEFORE the s4
  run starts, computed from the s2 13000→13500 reference. If s4 starts or finishes before
  ε is fixed, the gate is AMBIGUOUS (threshold chosen after seeing s4) and void.

## s3 gate (KV reuse, claimed bit-exact vs s2)
- Rebuild to a NEW binary first (do not replace the block-B binary).
- Bit-exactness must be shown on >= 3 checkpoints (e.g. 10000, 11500, 13000) and on
  step-level LOSS and GRADIENT buffers for >= 20 steps each — not only the final eval.
- ADOPT iff loss buffers and gradient buffers are byte-identical (sha256) on all three
  checkpoints and all step-level probes, and the 19,683-window eval matches s2 exactly.

## threads gate (determinism)
- Known caveat: FP reductions in a different order can differ in the last bits, so
  cross-thread-count bit equality is not assumed attainable.
- Gate: (a) FIXED thread count N, repeated run -> IDENTICAL checkpoint sha256;
  (b) different N -> last-bit deltas expected; judged by metric equivalence within the
  same 0.005 tolerance (valid_loss/full_loss vs the single-thread reference), not by SHA.
- Pre-declared: cross-N SHA equality is NOT required; fixed-N repeat SHA equality IS.

## Per-save durability (runner v2.5)
Every checkpoint save is uploaded to HF (playra/hslm-t27-2m) with sha, so HF + API check is
the durability instance per save; workspace is primary, external disk optional third copy.
HF_EVERY sets per-save frequency (default 1 = every save; 5 = every 500; milestones 10000/
13000/18000 are always uploaded). After 3 consecutive per-save failures the runner logs
HF_UPLOAD_BACKOFF loudly and pauses per-save uploads; milestones are still attempted with
loud failure flags. HF upload failure never stops training (workspace is primary).

## Build v2 + self-tests (2026-12-14 20:17)
- New binary `build/train_hslm_v2` (from current source, zig 0.16.0, ReleaseFast),
  sha256 `316250b75afa57b41702e62cf37b397be1c04996fd4ac4891e804e0cfbbdd134`.
  The block-B binary (`train_hslm`, sha256 `78dabff1…`) is unchanged and still in use.
- `zig test` on the source: **42/42 pass**, including: threads 1/2/3 give one step the same
  bits at speed 2 and 3; 1 vs 3 threads the same bits at speed 4; resume-then-continue
  matches the control to the bit; state digest catches a flipped byte; corrupted/wrong-version
  checkpoints refused; finite-difference gradient checks pass.
- These are correctness gates. The s3 speed A/B and the s4/threads data gates still wait
  for block B to finish (owner rule: no measurements during block B).
