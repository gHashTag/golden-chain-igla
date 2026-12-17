#!/bin/bash
# Block C launcher (launchd KeepAlive wraps this). s3 = v2 binary, speed 3, 13000->18000.
# Writes /tmp/hslm/block.env (recorded mode), runs the runner, and holds the Mac awake
# (caffeinate -i -s -w <runner pid>) for as long as the runner/trainer lives.
# On crash/non-zero exit the wrapper exits non-zero -> launchd KeepAlive restarts it,
# which resumes from the last verified checkpoint with the SAME recorded mode.
set -u
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:/Users/playra/.local/bin"
W=/Users/playra/golden-chain-igla-task
# safe-pause respect: if the cron put a pause up, do not start/restart.
# NOTE: the PAUSE check MUST come BEFORE recording the mode — otherwise a
# refused start still overwrites /tmp/hslm/block.env, and the cron then
# auto-restarts with a stale binary/target that no longer matches the live run.
if [ -f "$W/state/PAUSE" ] || [ -f /tmp/hslm/PAUSE ]; then
  echo "$(date -u +%FT%TZ) PAUSE active - not starting block C" >> "$W/receipts/cron.log"
  exit 0
fi
# record the mode (cron restarts use this; no silent old-binary fallback)
printf 'BIN=./train_hslm_v2\nSPEED=3\nTARGET=18000\n' > /tmp/hslm/block.env
cd "$W/build" || exit 1
HSLM_BIN=./train_hslm_v2 HSLM_SPEED=3 "$W/scripts/run_phase3.sh" 18000 >> "$W/receipts/run_phase3.log" 2>&1 &
RUNNER_PID=$!
# hold the Mac awake while the runner (and its trainer) live; releases when they exit
caffeinate -i -s -w "$RUNNER_PID"
wait "$RUNNER_PID"
exit $?
