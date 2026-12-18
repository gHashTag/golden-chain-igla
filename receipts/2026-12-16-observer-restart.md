# Observer restart / stop reason / STALL — 2026-12-16

## Stop reason (pid 41359)
- pid 41359 is **gone** (`ps -p 41359` → no row). The journal's last entry from it was
  `watcher start (pid 41359)` at 13:14:36, then nothing (the wrong CKPT path meant no
  SNAP/BEST; the loop only logs on events).
- The script has **no self-exit path** (`while true; … sleep 120; done`), so it did **not
  exit on its own** — it was **killed externally**. Most likely the gateway background-process
  cleanup/session (its parent), or the user. (Cannot fully distinguish parent-kill vs
  user-kill without the gateway logs, but there is no self-exit path.)

## Fixes applied to the existing script (debt fixes, not a new .sh)
- `CKPT=/tmp/hslm/ws/checkpoints` → **`CKPT=/tmp/hslm`** (the real flat `ckpt_<step>.bin/.state`).
- `sha256sum` (GNU, not on macOS) → **`shasum -a 256`**.
- `pgrep -x train_hslm_v2 || pgrep -x train_hslm` → **`pgrep -x train_hslm_v2` only** (the C binary).
- **STALL guard added (write-only):** if the newest `ckpt_*` is older than ~20 min
  (checkpoint every 100 steps ≈ 7 min; >3× median) → `ALERT STALL: newest ckpt <step> is <age>s old (>20 min)`.
  Only writes to the journal — **does not kill or restart** the trainer.

## Restart (within the formalized exception)
- Restarted as a tracked background process: **pid 58401** (`proc_e389ddabde77`), RUNNING.
- Journal: `watcher start (pid 58401)` at 13:51:23.

## Missed snapshots — caught up
Copied `ckpt_18500 … ckpt_19100` (bin+state, 14 files) from `/tmp/hslm` to `snapshots/`,
re-read byte-for-byte, sha256 of each copy == original (**14 match, 0 mismatch**), and logged
as `SNAP-LATE` (real copy time 13:51:12–13) in `receipts/merge-journal.log` — marked LATE so
they don't look like snapshots taken at write time.

## Verification (fix works)
- `shasum -a 256 /tmp/hslm/ckpt_19000.bin` → `50afcc275ff3062a3f22dcc4c8dd1b9c8e1af712440167c32ae1cd9cad961694` — **matches** the recorded value.
- `merge-journal.log` now holds 14 `SNAP-LATE` entries + `watcher start (pid 58401)`.
- The observer's **first ongoing SNAP** will be at the next 500-multiple (19500); the missed
  ones (18500–19100) are the LATE catch-up above.

## Block E
Not starting (no confirmation). If it starts, its autostart must rely on this **working
STALL control** (now live, pid 58401) so E does not begin after a hung D without a signal.