# Pre-declared gate thresholds (written BEFORE any s4/threads run runs)

Owner instruction 2026-12-14: the eval tolerance was never calibrated by observed spread;
for the s4 gate a numeric threshold must be in this receipt BEFORE the run, not after.

## Eval determinism note
The full eval (19,683 fixed windows) is a single-threaded f64 forward pass over fixed
weights/windows — expected deterministic, so any s2-vs-s4 delta at 13500 is training-side
(int8 numerics), not eval noise. Determinism itself is verified at the gate by re-running
one eval and comparing (if it ever differs, that becomes the story).

## s4 gate (13000→13500, int8 matmuls)
- Reference: s2 run 13000→13500, full eval at 13500 (valid_loss, full_loss).
- Treatment: s4 run 13000→13500, full eval at 13500 (same protocol).
- ADOPT iff, relative to the s2 13500 eval: |Δ valid_loss| <= 0.005 AND |Δ full_loss| <= 0.005,
  AND the 500-step train-loss curve stays within the s2 run's own observed band
  (no divergence trend), AND no NaN/inf, AND block completes cleanly (rc 0, io_fail 0).
- The 0.005 figures are the pre-declared numbers (same scale as GATE-RULES); if the s2
  reference itself is later re-run and differs, re-declare here before starting s4.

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

## Per-save durability (runner v2.4)
Every checkpoint save is uploaded to HF (playra/hslm-t27-2m) with sha, so HF + API check is
the durability instance per save; workspace is primary, external disk optional third copy.
HF upload failure logs HF_UPLOAD_FAIL and is reported — it does not stop training.
