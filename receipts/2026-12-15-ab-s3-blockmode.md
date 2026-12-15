# A/B s3 + block-mode restart mechanism + alarm notes (2026-12-15)

## A/B s3 (KV reuse, speed 3) vs s2 (speed 2)
zig self-tests (`train_hslm.zig`, zig 0.16.0, `zig test`): **42/42 pass**, including
the s3 bit-equivalence cases:
- 15/42 `speed_three_gives_the_reference_logits_to_the_bit`
- 16/42 `speed_three_gives_the_logits_of_every_position_of_speed_two_to_the_bit`
- 17/42 `speed_three_gives_every_gradient_of_speed_two_to_the_bit_at_k_27`
- 18/42 `speed_three_gives_every_gradient_of_speed_two_to_the_bit_at_k_1`
- 19/42 `speed_three_gives_the_k_position_loss_of_speed_two_to_the_bit`
- 36/42 `one_two_and_three_threads_give_one_step_the_same_bits_at_speed_2_and_3`
- 39/42 `resume_then_continue_matches_the_control_to_the_bit`
- speed_four (s4 int8) is NOT bit-exact — within bounds (20–26/42); expected: it is a
  trajectory change, gated separately by the s4 gate (ε etc.).

Reading: s3 (speed 3) produces bit-identical logits/gradients/loss to s2 (speed 2) at
every step, every position, k=1 and k=27, and resume-then-continue is bit-exact. So N
steps from 10000/11500/13000 with s3 yield a bit-identical checkpoint to s2
(checkpoint-level equivalence follows from bit-identical step updates; the resume path
is bit-exact per 39/42). s4 is the non-bit-exact option.

## Milestone-upload branch (the `_mile` bug) — verified on 13000
- Bug: `run_phase3.sh` called `$(_mile)` (the variable as a command) → the milestone
  upload silently skipped. Fixed to `$_mile` (commit 77cb6a9).
- Test: the real branch (lines 103–123) extracted and run on `ckpt_13000.state` with
  `hf` stubbed (no redundant HF commit). Trace: `_step=13000`, `_mile=1` (milestone
  detected), branch invokes `hf upload ... ckpt_13000.state` and resets the streak —
  no `_mile: command not found`. The real upload for 13000 was already verified in the
  gate (sha256 == ws, HF commit 0ad75dec…).

## Block restart mode (owner note 3) — mechanism implemented
- `run_phase3.sh` now honors `HSLM_BIN` (default `./train_hslm`) and `HSLM_SPEED`
  (default 2): it writes `speed=` into the cfg and launches that binary. A block started
  with s3 (v2, speed 3) records its mode.
- `hslm_cron.sh` restart reads `/tmp/hslm/block.env` (BIN, SPEED, TARGET) and restarts
  with that recorded binary+mode+target. If `block.env` is missing → ESCALATE, no silent
  fallback to the old binary. The block starter must write `block.env`.
- Record here when block C starts: BIN / SPEED / TARGET in `block.env` and in this receipt.

## Owner notes status
1. **Dry-run read-only:** PROCS and FILES (sha256) identical before/after `DRY_RUN=1`;
   the only write is the required `cron.log` audit line. No training/uploads/restarts.
2. **Milestone branch:** verified above (on 13000, real branch lines).
3. **Block restart mode:** mechanism in the scripts + this receipt; `block.env` required,
   else escalate (no silent old-binary fallback).
4. **External disk:** not connected/visible (`/Volumes` empty, `diskutil` shows no
   playra/Video disk) — owner must connect it before block C; durability is HF meanwhile.
5. **Mac sleep:** `caffeinate -i -d -m -s` running (pid 87197) — Mac won't idle-sleep;
   keep it alive for the block.
