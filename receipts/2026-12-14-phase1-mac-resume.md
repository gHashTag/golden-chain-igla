# Phase 1 receipt — Mac restore + resume gate (2026-12-14)

## Run 1: pilot resume 8000 -> 8010 (pinned reproduction)

- cfg: steps=8010, total=8010, resume=8000, seed=1729, eval_windows=19683 (`receipts/pilot_8000_8010.log`)
- corpus: /tmp/hslm/train.tok sha `9631d315…`, valid.tok `d076d9e8…` — both match the model-card pins (reproduced bit-for-bit from TinyStories raw by `hslm_corpus.t27`)
- checkpoint: HF `playra/hslm-t27-2m` ckpt_8000.state sha `9034e049…`, legacy digest=0 migrated in a copy → digest `539461042`, migrated sha `e5bcdac0…` — all three match RECEIPT (GOLDEN_CHAIN_CPU_RESUME_V1, 2026-11-16)

| Metric | RECEIPT 2026-11-16 | This run | Match |
|---|---|---|---|
| step 8000 baseline valid_loss / ppl | 3.2292 / 25.26 | 3.2292 / 25.26 | bit-for-bit |
| step 8000 full loss / ppl | 3.2352 / 25.41 | 3.2352 / 25.41 | bit-for-bit |
| step 8010 valid_loss / ppl | 3.2287 / 25.25 | 3.2287 / 25.25 | bit-for-bit |
| step 8010 full loss / ppl | 3.2354 / 25.42 | 3.2354 / 25.42 | bit-for-bit |
| ckpt_8010 written | read back byte-equal | read back byte-equal | match |

Metrics (externally measured, `/usr/bin/time -l`; trainer timers WORKED this time — no 0.00):

- tok_per_s 383.0 (trainer), s_per_step 4.6524, steps/hour ≈ 774
- peak RSS 1,426,505,728 B ≈ 1.33 GiB; peak memory footprint 1,304,219,136 B
- wall 2876.62 s total = ~2 × 23.5 min full evals (19,683 windows, single core) + 46.5 s of 10 steps
- rc 0, io_fail 0

## Run 2: reload proof 8010 -> 8011 (gate condition)

- cfg: steps=8011, resume=8010, seed=1729, eval_windows=243 (`receipts/reload_proof_8010_8011.log`)
- header confirms `from_step 8010` — ckpt_8010.state loaded back through the digest-checked loader
- step 8011 trained: train_loss_last27 3.1986, valid 3.2334 / 25.37, gnorm 0.2983, s_per_step 10.15 (cold first step), tok_per_s 175.6
- ckpt_8011 written and read back byte-equal; rc 0, io_fail 0
- (eval numbers here are 243-window, functional only — not comparable with the 19,683 protocol)

## Verdict

PHASE 1 GATE: **PASS** — baseline bit-for-bit, continuation step finite, checkpoint round-trips.

## Defects / notes

- The trainer runs a FULL eval at every resume start and at the end: budget ~23 min per 19,683-window eval single-core (matches the owner's correction; the old 6–8 min estimate was wrong for this machine).
- tok_per_s/s_per_step printed real values on resume (the 0.00 timer defect did not reproduce on this build).
- Operational lesson applied: runs now start via tracked background processes only; the runner (`scripts/run_continuation.sh`) rsyncs every new checkpoint from /tmp into `checkpoints/resume-2026-12-14/` every 60 s and copies states + final bin + SHA256SUMS to the external disk after exit (second medium).
