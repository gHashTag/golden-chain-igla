# 3% rule revised (2026-12-16)

Replaces: "STOP at +3% s/step or GAP" (single 100-step window check).

NEW rule: Use a 500-step sliding window moving average against a baseline
of ≈4.08 s/step, measured from ckpt mtimes (consistent across runs). Do NOT
stop or throttle based on a single 100-step window — natural variance over
15 recent windows shows 3.817–4.399 s/step (−6.4% to +7.8%), which drowns
any +3% threshold.

Instead: compute a rolling 500-step average; if it drifts persistently
outside ±3% from 4.08, investigate load context (swap, process count, wall
clock time). Use paired windows "before / after" load events on the same
checkpoint interval, not isolated values.

This is a monitoring/reporting rule, not a hard stop — block C should
continue through normal fluctuations. The 3% threshold was too coarse and
produced false STALL triggers (confirmed: the storm's false STALLs were due
to 134.84 s/step crawl under 31 GB swap, not a genuine slowdown signal).

Baseline: 4.08 s/step (from checkpoint mtimes + 1600/6726 verification).
Measure: 500-step windows from ckpt mtimes. Current live baseline (last 5
windows): 3.857 s/step (trainer currently operating below the 4.08 long-term
mean, likely due to reduced contention after storm subside).
