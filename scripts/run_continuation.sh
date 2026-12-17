#!/bin/bash
# Continuation run 8010 -> 8510 (+500 steps) with persistent checkpoint backup.
# Lesson applied (owner, 2026-12-14): checkpoints must never live only in /tmp.
# - trainer writes /tmp/hslm/ckpt_<step>.state/.bin (paths hardcoded by the spec)
# - this runner rsyncs every new ckpt into the persistent workspace dir every 60 s
#   and after trainer exit, then hashes everything.
set -u
W=/Users/playra/golden-chain-igla-task
OUT="$W/checkpoints/resume-2026-12-14"
LOG="$W/receipts/run_8010_8510.log"
mkdir -p "$OUT"
# safe-pause: refuses to start while a PAUSE marker exists (persistent state/ or /tmp/hslm)
if [ -f "$W/state/PAUSE" ] || [ -f /tmp/hslm/PAUSE ]; then
  echo "PAUSE active - launch refused" >> "$W/receipts/run_8010_8510.log"
  exit 1
fi
cd "$W/build" || exit 1

/usr/bin/time -l ./train_hslm > "$LOG" 2>&1 &
TPID=$!
while kill -0 "$TPID" 2>/dev/null; do
  rsync -t /tmp/hslm/ckpt_8*.state "$OUT/" 2>/dev/null
  rsync -t /tmp/hslm/ckpt_8*.bin "$OUT/" 2>/dev/null
  sleep 60
done
rsync -t /tmp/hslm/ckpt_8*.state "$OUT/" 2>/dev/null
rsync -t /tmp/hslm/ckpt_8*.bin "$OUT/" 2>/dev/null
( cd "$OUT" && shasum -a 256 *.state *.bin > SHA256SUMS.txt 2>/dev/null )

# Second copy on another medium (owner rule 2026-12-14: a checkpoint that lives
# only on one disk does not exist). External backup disk, states + final bin.
EXT="/Volumes/Video:Foto:Doc Playra/Mac-code-backup-playra-20261210/hslm-checkpoints-2026-12-14"
if mkdir -p "$EXT" 2>/dev/null; then
  cp -p "$OUT"/ckpt_8*.state "$OUT"/SHA256SUMS.txt "$EXT"/ 2>/dev/null
  cp -p "$OUT"/ckpt_8511.bin "$EXT"/ 2>/dev/null
  ( cd "$EXT" && shasum -a 256 ckpt_8*.state ckpt_8511.bin > SHA256SUMS-EXTERNAL.txt 2>/dev/null )
  df -h "$EXT" | tail -1
  echo "EXTERNAL_COPY_OK=$EXT"
else
  echo "EXTERNAL_COPY_FAILED (destination not writable or full)"
fi

wait "$TPID"
RC=$?
echo "TRAIN_RC=$RC"
echo "EVAL_BASELINE_AND_STEPS_IN_LOG=$LOG"
tail -20 "$LOG"
