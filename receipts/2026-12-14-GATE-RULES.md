# Gate rules (owner contract 2026-12-14, refined)

## Gate at 8511 (decides Phase 3)

- Decided ONLY by the full eval (19,683 windows) of ckpt_8511 via `cfg/phase2-full-eval-8511.cfg` (0 train steps).
- Baseline to compare (published, bit-for-bit reproduced): step 8000 valid 3.2292 / ppl 25.26; full 3.2352 / ppl 25.41.
- **Tolerance (stated):** PASS if full-eval `valid_loss <= 3.2352 + 0.005 = 3.2402` AND finite. A result <= 3.2352 is a strict beat; between 3.2352 and 3.2402 is a match-within-tolerance; above 3.2402 is a FAIL -> stop and report.
- The 4 metrics are reported each gate: tokens/s, s/step, steps/hour, peak RSS (measured externally; trainer profile printed where available).

## Later gates (10000, 13000, 18000)

- Full eval (19,683 windows) at each gate; same comparison against the step-8000 baseline values above; same tolerance.
- Stop conditions: NaN/inf loss; a full-eval regression beyond tolerance; free disk < 10 GB on the working volume.

## Storage

- Milestones (8000, 8511, 10000, 13000, 18000): >= 2 places, one durable (HF `playra/hslm-t27-2m` after owner `hf auth login`), each with sha256 in the RECEIPT.
- External disk (234 MiB free): milestone `.state` + final `.bin` + SHA256SUMS only; intermediate `.state` stay on the internal SSD (workspace).
- No deletions of other data on the external disk (good-time-agency backup stays).
