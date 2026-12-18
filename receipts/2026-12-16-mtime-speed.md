# mtime-based speed (correction) — 2026-12-16

The trainer log field `s_per_step` is **not recalculated per window** (it is a cached /
accumulated average): `3.8931` was identical at step 18500 and 18600, and `3.9360` at
19000 came from that field. For speed, the reliable measure is the checkpoint `.bin`
mtime (disk write times), not the field.

## Method
- Checkpoint `.bin` mtimes (`stat -f %Sm`, local +07), per-100-step interval Δ/100.
- Checkpoints: `/tmp/hslm/ckpt_<step>.bin` (repo mirror identical).

## Per-100-step mtime-based s/step (D, after first checkpoint)
| interval | Δ (s) | s/step |
|---|---|---|
| 18100→18200 | 393 | 3.930 |
| 18200→18300 | 428 | 4.280 |
| 18300→18400 | 403 | 4.030 |
| 18400→18500 | 370 | 3.700 |
| 18500→18600 | 407 | 4.070 |
| 18600→18700 | 428 | 4.280 |
| 18700→18800 | 432 | 4.320 |
| 18800→18900 | 412 | 4.120 |
| 18900→19000 | 368 | 3.680 |

`18000→18100`: 21896 s / 100 = 219 s/step — **D block start / first checkpoint**, not
steady-state (do not use for speed).

## Windows
- **18500→19000 (500 steps, includes post-test): 4.094 s/step** (2047 s / 500) — this
  replaces the field's `3.9360`.
- **18600→19000 (400 steps, post-test): 4.100 s/step** (1640 s / 400).
- **18700→19000 (300 steps, post-test): 4.040 s/step** (1212 s / 300).

## t27b test impact (during the test runs, before the 13:05 SUMMARY)
| interval | s/step |
|---|---|
| 18200→18300 | 4.280 |
| 18300→18400 | 4.030 |
| 18400→18500 | 3.700 |

These sit inside the normal 3.68–4.32 band. **Side-test influence not detected; method
sensitivity ~±8%** — the 3.68–4.32 spread is wider than ±8%, so a sub-10% effect cannot
be separated from noise. This is *not* "minimal": it is below the detection threshold.

## Limitations / ETA
- **No clean pre-test disk window:** `18000→18100` (219 s/step) is the D block start /
  first checkpoint, so there is no steady-state baseline before the first test on disk —
  the same limitation as with the builds (to be recorded, not hidden).
- **ETA:** at ~4.1 s/step, D end (23000) is ~**18:15**, not 18:00.

## Field vs disk
- Field: 18500 = 3.8931, 18750 = 4.1769, 19000 = 3.9360 — cached/accumulated (3.8931
  identical at 18500/18600), NOT per-window.
- Disk (mtime): per-interval 3.68–4.32 (avg ~4.10); 18500→19000 = 4.094.
- The after-window `3.9360` is from the field → **recalculated by disk: 4.094** (18500→19000)
  or **4.100 / 4.040** (post-test windows).