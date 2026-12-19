# REGRESSION_TEST.md — eval_hslm_v2 patch verification

## What was patched
Four edits to `specs/ml/eval_hslm_v2.t27`:
1. Added per-window storage: `ev_win_p27[4096]f64`, `ev_win_b27[4096]f64`, `ev_win_n: usize`.
2. `ev_try_window` now stores the per-window p27 mean (sum of positions 27–80, divided by 54) into `ev_win_p27`.
3. `ev_baseline27_run` now stores per-window b27 sums into `ev_win_b27` and recomputes `ev_sum_b27`/`ev_n_b27` from them for backward compatibility.
4. `ev_main` writes `/tmp/hslm2/eval_<step>_windows.txt` with header `p27_mean b27_mean` and one row per fitting window.

Also fixed two Zig compile errors: variable shadowing (`var p` → reuse outer `p`) and ignored non-void value (`_ = host_close(win_fd)`).

## Build
```
zig build-exe specs/ml/eval_hslm_v2.zig -O ReleaseSafe -fno-strip -femit-bin=/tmp/eval_hslm_v2_patched
```
Result: `/tmp/eval_hslm_v2_patched` (473656 bytes, built 2026-12-19 18:33).

## Regression test (step 31000, 243 windows, baseline27=1)
Patched binary run (`/tmp/eval_v2_243_final.txt`):
```
eval step 31000 windows 243 positions 19683 last_loss 3.1972 last_ppl 24.46 full_loss 3.1672 full_ppl 23.74 kv_dtype 0 b27_loss 3.1009 b27_positions 13122
```

Windows file `/tmp/hslm2/eval_31000_windows.txt` (243 data rows):
- mean of `p27_mean` column = **3.2290** (matches receipt pos27+ 3.2290 exactly)
- mean of `b27_mean` column = **3.1009** (matches eval line b27_loss 3.1009)

Unpatched binary with same config (`/tmp/eval_unpatched_243.txt`):
```
eval step 31000 windows 243 positions 19683 last_loss 3.1972 last_ppl 24.46 full_loss 3.1672 full_ppl 23.74 kv_dtype 0 b27_loss 3.1009 b27_positions 13122
```
→ **Identical**. The patch introduces no regression: pos27+ mean and b27_loss match the unpatched binary bit-for-bit.

## Note on 3.1104
The receipt's `b27_loss 3.1104` was from **step 28000, 81 windows** (`/tmp/hslm2/eval_28000.txt`), not from 31000/243. The 31000/243 measurement gives 3.1009 for both patched and unpatched binaries. The 3.1104 is not expected to reproduce at 31000/243.

## Control evaluation
Created `specs/ml/eval_hslm_control.t27` (copy of eval_hslm_v2 with CONTEXT_LEN=27, baseline27 loop changed to `p < 81`, paths changed to `/tmp/hslm/`). Compiled to `/tmp/eval_hslm_control`.

Control (v1, ctx 27) at step 31000, 243 windows, baseline27=1:
```
eval step 31000 windows 243 positions 6561 last_loss 3.0753 last_ppl 21.66 full_loss 3.0090 full_ppl 20.27 kv_dtype 0 b27_loss 3.0492 b27_positions 13122
```
Control windows file: 243 rows, mean b27_mean = 3.0492.

## Bootstrap results (paired bootstrap on per-window differences)

The gap is a paired difference: d_i = pos27+_v2,i − b27_ctrl,i on the same window i (window alignment confirmed: corr(v2 b27, ctrl b27) per window = 0.9797). The correct procedure resamples the d vector; independent resampling of v2 against a constant control mean overestimates the width ~3x (std(d)=0.105 vs std(p27_v2)=0.346).

Step 31000 diagnostic: mean(d) = 0.1798, std(d) = 0.1051, SE = 0.0067, 95% CI = mean ± 1.96·SE = [0.1665, 0.1930], width 0.0264.

Paired bootstrap (5000 resamples of the d vector):
- gap@29000: point 0.4593, 95% CI [0.4407, 0.4778] (width 0.037)
- gap@31000: point 0.1798, 95% CI [0.1666, 0.1927] (width 0.026)

Gap change 29000 → 31000 (paired bootstrap over the per-window change vector d31_i − d29_i, window alignment across steps confirmed: corr(v2 b27@29000, v2 b27@31000) = 0.9791, corr(ctrl b27@29000, ctrl b27@31000) = 0.9781):
- point −0.2795, 95% CI [−0.2964, −0.2633] (width 0.033); observed value inside the CI, zero outside.

All intervals exclude 0. v2 is worse than both the fair baseline (v2's own b27) and the control (v1 ctx-27) on positions 27–80, with high statistical confidence.

## Verdict
**NO-GO for the four-day run at this budget (3000 steps, constant lr=1e-4).** v2 pos27+ 3.2290 is worse than:
- fair baseline (v2's own b27 3.1009): gap +0.1281, CI [0.1162, 0.1398]
- control (v1 ctx-27 at 31000, b27 3.0492): gap +0.1798, CI [0.1665, 0.1930]

The gap narrows significantly from 29000 to 31000 (change −0.2795, CI [−0.2964, −0.2633]), but the reduction slows (−0.196 → −0.084); three points do not establish convergence to zero — the gap may stabilize near +0.12. Whether it converges with more steps or a decaying lr is an open question (needs step 32000+ or a decaying-lr run).