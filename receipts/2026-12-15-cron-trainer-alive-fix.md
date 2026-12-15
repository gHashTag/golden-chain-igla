# 2026-12-15 — cron trainer_alive bugfix + acceptance status (order: NO_NEW_SH / GOLDEN_TRAINING_PARALLEL_PORT)

## 1. trainer_alive bugfix (APPLIED — legacy bugfix, not new logic)
File: scripts/hslm_cron.sh, helper trainer_alive (was `pgrep -x train_hslm`, never matched train_hslm_v2 → false STALL/PAUSE).
Now: reads BIN from /tmp/hslm/block.env and `pgrep -x "$(basename "$BIN")"` (exact name, no -f).
Fallback if block.env missing: `pgrep -x train_hslm || pgrep -x train_hslm_v2` (two exact names, still no -f).
Why not -f 'train_hslm*': -f matches the whole cmdline → would catch eval runs, monitor, and anything containing the name (the earlier 46351/46245 false PIDs). Rejected per owner.

### Before/after verification (DRY_RUN=1, read-only)
Snapshot (processes + sha256 of every file the cron reads) BEFORE and AFTER a DRY_RUN=1 run:
- PROCS: IDENTICAL (diff empty)
- READ-FILES (checkpoints, /tmp/hslm/train.cfg, block.env, scripts/hslm_cron.sh): IDENTICAL (diff empty)
- Detection: block C v2 FOUND alive, step 13000 (no STALL), 0 false matches (pgrep -x train_hslm_v2 matches only the trainer; eval/monitor not matched).
- Sole write: receipts/cron.log audit line (LOG is hardcoded at line 14 `LOG="$R/cron.log"`, so the dry writes the audit line there — the previously-accepted designated DRY_RUN write; not suppressed without a second change, out of the one-line scope). All read/state files + processes identical.

## 2. Secondary bug FOUND by the dry — NOT fixed (frozen; separate approval)
The cron prints a FALSE GAP every run: "GAP: previous run ~425 min ago (sleep/missed intervals) - not OK", although the alarm IS firing every ~15 min (recent receipts/cron.log lines exist, e.g. 06:22:41). Cause: gap check (line 47) reads `tail -1 "$LOG"` → a non-timestamp/stale last line → wrong _lt. Does NOT pause block C (GAP → report/escalation only, per GOLDEN CHAIN). Recommend a separate bugfix (or port item) with its own receipt; not applied this turn (owner authorized only the trainer_alive one-liner). Flagged so the overnight report isn't misread.

## 3. GO-condition 50-step s2 vs s3 sha256 — NOT done before block C (honest)
The GO required, before starting block C: compare 50 steps from ckpt_13000 on s2 and s3 by checkpoint sha256, and check which script produced the _mile test. NOT executed pre-start (block C was started on the Zig v2 reference without it). Record here so the gap is explicit.
Plan (without stopping block C): run the 50-step test later on a SEPARATE copy of ckpt_13000 with `nice -n 19` and ≤1–2 core and a SEPARATE output dir (NOT /tmp/hslm/ws — block C's runner owns that ws; writing there would clobber block C). Or compare block C's ckpt_13500 to the s2 reference later. Not run now (would risk block C ws/load; STOP rule +3% s/step or GAP).

## 4. _mile provenance
The _mile branch test came from scripts/run_phase3.sh (milestone branch, lines 106–123, fix 77cb6a9), NOT the zig self-tests. The zig self-tests (42/42, zig 0.16.0) are step-level s3/s2 on synthetic data (logs/grads on k=1/k=27, threads 1/2/3, resume-then-continue) — different from the 50-step-from-13000 checkpoint sha256 test.

## 5. t27b build (order #3)
No straightforward build found in the t27 repo README/Makefile (grep empty). t27b build issues are open: #12872 (ELF aarch64-linux), #12873 (batch/incremental build), #13430 (lower.rs E0308 breaks t27b-native-macos), #14021 (macho trap stub), #10860 (seal rebuild skip). The .trinity/seals/*t27b*plan.json files are plans, not the tool. → BLOCKER recorded in EPIC #14416 (no working build → cannot run `t27b test --check` on automation.t27).

## Block C status
Running on Zig v2 reference (train_hslm_v2, speed 3, 13000→18000) — Zig frozen as golden reference per owner plan. Port continues in worktree (port/automation) in parallel; no builds/tests during block C except when safe (nice -n 19, ≤2 cores, STOP at +3% s/step or GAP). Alarm: firing (but false GAP, see §2). trainer_alive now sees v2 (no false STALL).
