# 2026-12-15 — false GAP bugfix (hslm_cron.sh, legacy, SEPARATE commit from trainer_alive fix)

## Root cause (owner's timezone hypothesis — CONFIRMED)
cron.log timestamps are UTC, e.g. `2026-12-15T06:24:57Z`. The gap check did:
  _lastlog=$(tail -1 "$LOG" | awk '{print $1}')
  _lt=$(date -j -f "%Y-%m-%dT%H:%M:%SZ" "$_lastlog" +%s)
macOS `date -j -f` treats the trailing `Z` in the FORMAT as a literal, not a UTC designator, and parses the
time as LOCAL (+07). So `_lt` = 2026-12-14T23:24:57Z (7h05 before `date +%s` = 06:29Z) -> false ~425-min
GAP every run although the alarm fired every ~15 min (recent cron.log lines existed). 
Diagnosis printed: TZ +07, now epoch 1797316168 (06:29Z), _lastlog token 06:24:57Z, _lt parsed 1797290697 (23:24Z prev day), gap 424 min.

## Fix (separate commit)
Compare epochs via a service file, no log-tail parsing:
  LAST_EPOCH="$R/last_run_epoch"
  _now=$(date +%s)
  if [ -f "$LAST_EPOCH" ]; then _lt=$(cat ...); [ valid ] && [ $(( _now-_lt )) -gt 1200 ] -> say "GAP: ..."; fi
  date +%s > "$LAST_EPOCH"
GAP line format unchanged; cron.log audit untouched (not changed a second time). Only new write: receipts/last_run_epoch (service file).

## Verification (DRY_RUN=1)
- before/after: PROCS IDENTICAL; READ-FILES (checkpoints, train.cfg, block.env, cron script) IDENTICAL.
  Sole writes: receipts/last_run_epoch (new service file) + the cron.log audit line (designated, unchanged format).
- 3 consecutive DRY_RUN: no false GAP (all OK).
- COPY with artificially old last_run_epoch (3600s): GAP OK ("previous run 60 min"). COPY recent (60s): no GAP OK.
  (W is hardcoded in the script, so the copy test used a sed'ed copy W=/tmp/gaptest with its own receipts; the real-script runs used the real receipts.)

Separate commit from the trainer_alive fix (2f1fd75). No push (GO needed).
