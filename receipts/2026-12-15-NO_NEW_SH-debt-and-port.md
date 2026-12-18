# NO_NEW_SH — legacy freeze + temporary-layer debt (2026-12-15)

Owner rule: new automation logic belongs in .t27 (epic GOLDEN TRAINING), not in .sh/.py/.zig.
The scripts are frozen as LEGACY from now on: no new logic; only bug fixes, each with a receipt
note about the port. Tonight the working alarm stays as-is (no replacement during block C).

## Debt recorded (temporary .sh layer, added this session — to be ported, not norm)
In `scripts/hslm_cron.sh` (legacy, temporary):
- stall branch: PAUSE file + 3-restarts-per-hour cap + NaN/inf → stop + one restart from last
  checkpoint, then safe pause;
- run-start audit line: recorded mode (BIN/SPEED/TARGET) + binary sha + GAP detection
  (>20 min since last run = sleep/missed intervals, logged as GAP not OK);
- step-1 progress = max(TLOG step, newest synced checkpoint) so sparse step logging can't false-STALL;
- 18000 gate: full eval 18000 (19,683 windows) + table + receipt + HF publish + T27L + STOP
  (s4/threads need separate GO).
In `scripts/run_phase3.sh` (legacy, temporary):
- HSLM_BIN / HSLM_SPEED support (writes speed into cfg, launches that binary) so a block's
  recorded mode is used on restart instead of silently falling back to the old binary.

These are the temporary layer. They must be ported to .t27 (event→action solver + thin syscall
module) and accepted by equivalent behavior before any replacement. Until then: bugfixes only,
each noted here or in the task as a port item.

## Tonight risk found (NOT fixed — you said don't touch the running alarm)
`hslm_cron.sh` step-1 `trainer_alive` uses `pgrep -x train_hslm`, which does NOT match the
block-C binary `train_hslm_v2` → the alarm can report "trainer DEAD" while the v2 trainer runs,
false-STALL, restart (counted) and after 3/hour write PAUSE → could halt block C overnight.
This is a bug (one-line fix: match any `train_hslm*`), but per your order I am NOT editing the
running cron tonight. It is port priority #1 (the .t27 `Observed.trainer_alive` must match any
train_hslm* process — see automation.t27). Flag for your decision: allow the one-line bugfix,
or I carry it as the first port item. The trainer KeepAlive job keeps the trainer alive regardless.

## Port (separate task, epic GOLDEN TRAINING)
- Worktree /tmp/golden-training-port, own branch. No changes to running trainer/runner/cron/plist/
  block.env/checkpoints/block-C receipts.
- Inventory: event → condition → action → side-effect (from both scripts).
- System calls needed: spawn, kill, file read/write, sha256, HTTP/hf upload, sleep, mount check,
  lock. For each: present in .t27/t27b today? Missing → blocker task (see #10902 for @extern/
  libSystem vs T27 OS PTY #10902) recorded in the epic, not worked around with a script.
- Pure .t27 state solver `specs/hslm/automation.t27` (no syscalls) + tests; thin syscall module
  separate (only what .t27 has). Acceptance = equivalent behavior (event→action table, dry-run
  read-only, matches script) on block B logs.
- Replacement of the alarm only between blocks and by GO. Tonight: untouched.

## 2026-12-16 update
- The one-off `after_window_waiter.sh` (waited for D ~19000, after-window check) is REMOVED
  from `/tmp/hslm` (exit 0, marker present; evidence: `receipts/2026-12-16-after_window_waiter.evidence.md`).
  It is not the until-D observer.
- The active temporary .sh layer is now **only the observer** `/tmp/hslm/d_watcher.sh`
  (bash, 46 lines / 2557 bytes) — to be deleted after D ends and `automation.t27` is ready.
  It reads `receipts/run_phase3.log` + `/tmp/hslm/ws/checkpoints`, copies checkpoints to
  `snapshots/`/`best/`, writes sha256/journal/best to `receipts/merge-journal.log` +
  `snapshots/`/`best/`; it does NOT write to `/tmp/hslm/ws` and does NOT kill the trainer.
- Legacy `scripts/hslm_cron.sh` / `run_phase3.sh` remain frozen (bugfixes only, port items).
