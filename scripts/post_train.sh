#!/bin/bash
set -u
# Post-training pipeline: after step 28000 completes, archive checkpoints,
# verify hashes, and copy to the T27 server. Does NOT restart training,
# does NOT push to main, does NOT create a release.
# Runs via crontab: */10 * * * * /bin/bash $HOME/golden-chain-igla-task/scripts/post_train.sh

W=$HOME/golden-chain-igla-task
LOCK=$W/state/post_train.lock
DONE=$W/state/post_train.done
LOG=$W/receipts/post_train.log

###############################################################################
# 1. PAUSE guard — do nothing if PAUSE is active on either path
###############################################################################
for p in "$W/state/PAUSE" /tmp/hslm/PAUSE; do
  if [ -e "$p" ]; then
    echo "$(date) PAUSE active at $p — post_train exiting" >> "$LOG" 2>&1
    exit 0
  fi
done

###############################################################################
# 2. Idempotency — if already done, exit cleanly
###############################################################################
[ -e "$DONE" ] && { echo "$(date) post_train already done ( $DONE exists )" >> "$LOG" 2>&1; exit 0; }

###############################################################################
# 3. Trainer must not be running — another instance may still be training
###############################################################################
if pgrep -f '[t]rain_hslm' >/dev/null 2>&1; then
  echo "$(date) trainer still running — post_train exiting, waiting for completion" >> "$LOG" 2>&1
  exit 0
fi

###############################################################################
# 4. Verify that ckpt_28000.state exists (training finished)
###############################################################################
if [ ! -e "/tmp/hslm/ckpt_28000.state" ]; then
  echo "$(date) NO ckpt_28000.state in /tmp/hslm — training may not have finished" >> "$LOG" 2>&1
  exit 0
fi

###############################################################################
# 5. Acquire lock — prevent double-run. Stale lock (PID dead or older than
#    6 hours) is auto-removed so a crashed process never blocks the script.
###############################################################################
if [ -d "$LOCK" ]; then
  LOCK_PID_FILE="$LOCK/pid"
  if [ -f "$LOCK_PID_FILE" ]; then
    LOCK_PID=$(cat "$LOCK_PID_FILE")
    if kill -0 "$LOCK_PID" 2>/dev/null; then
      echo "$(date) lock active (PID $LOCK_PID alive), another post_train running" >> "$LOG" 2>&1
      exit 0
    else
      echo "$(date) stale lock (PID $LOCK_PID dead), removing" >> "$LOG" 2>&1
      rm -rf "$LOCK"
    fi
  else
    # Lock dir without PID — treat as stale if older than 1 hour (mtime)
    LOCK_AGE=$(( $(date +%s) - $(stat -f %m "$LOCK" 2>/dev/null || echo 0) ))
    if [ "$LOCK_AGE" -gt 3600 ]; then
      echo "$(date) old lock (age ${LOCK_AGE}s, no PID), removing" >> "$LOG" 2>&1
      rm -rf "$LOCK"
    else
      echo "$(date) lock exists (no PID, age ${LOCK_AGE}s), another post_train running" >> "$LOG" 2>&1
      exit 0
    fi
  fi
fi
mkdir "$LOCK" 2>/dev/null || { echo "$(date) lock exists, another post_train running" >> "$LOG" 2>&1; exit 0; }
echo $$ > "$LOCK/pid"
trap 'rm -rf "$LOCK"' EXIT

###############################################################################
# 6. Determine checkpoint archive directory
###############################################################################
DATE_STR=$(date +%F)
D=$W/checkpoints/final-${DATE_STR}
mkdir -p "$D"

###############################################################################
# 7. Copy checkpoints and config into the archive directory
#    Always copy ckpt_28000 (freshly finished training) AND ckpt_24000
#    (fallback per owner convention). Also scan the training log for any eval
#    valid_loss entries and save checkpoints on BOTH sides of the best eval
#    step (floor and ceil to the 100-grid), since the best eval may not land
#    exactly on a checkpoint boundary.
###############################################################################
cp /tmp/hslm/ckpt_28000.* /tmp/hslm/ckpt_24000.* /tmp/hslm/train.cfg "$D"/ 2>/dev/null

# Parse the run_phase3.log for all eval valid_loss entries and find the best one
BEST_STEP="0"
BEST_VL="999.0"
BEST_FLOOR="24000"
BEST_CEIL="25000"
if [ -f "$W/receipts/run_phase3.log" ]; then
  # Extract step and valid_loss from lines like:
  # step 25400 objective last27 train_loss - train_ppl - avg_loss - valid_loss 3.1554 ...
  EVALS=$(grep -E '^step [0-9]+ objective' "$W/receipts/run_phase3.log" 2>/dev/null || true)
  if [ -n "$EVALS" ]; then
    # Find the line with the lowest valid_loss.
    # Note: BSD awk (macOS default) does NOT support match() with a third
    # capture argument (gawk-only), so iterate fields instead.
    BEST_LINE=$(echo "$EVALS" | awk 'BEGIN { v = 999.0 } /valid_loss/ { for (i=1; i<=NF; i++) { if ($i == "valid_loss") { if ($(i+1)+0 < v) { v=$(i+1)+0; s=$2 } } } } END { print s, v }')
    if [ -n "$BEST_LINE" ]; then
      BEST_STEP=$(echo "$BEST_LINE" | awk '{print $1}')
      BEST_VL=$(echo "$BEST_LINE" | awk '{print $2}')
      # Map the best eval step to floor and ceil checkpoints (100-grid)
      CKPT_FLOOR=$(printf '%d' "$(( (BEST_STEP / 100) * 100 ))")
      CKPT_CEIL=$((CKPT_FLOOR + 100))
      # Use whichever of floor/ceil has a checkpoint file; if both exist save both
      BEST_FLOOR="$CKPT_FLOOR"
      BEST_CEIL="$CKPT_CEIL"
      echo "$(date) best eval valid_loss=$BEST_VL at step $BEST_STEP -> floor ckpt_$CKPT_FLOOR ceil ckpt_$CKPT_CEIL" >> "$LOG" 2>&1
    fi
  fi
fi

# Always copy ckpt_28000 and ckpt_24000; also copy the floor/ceil checkpoints
# near the best eval step (if they differ from 28000/24000).
# ckpt_24000 lives in workspace/checkpoints/resume-2026-12-14/, NOT in /tmp/hslm
# (which was wiped on reboot). Check both locations.
WS_CKPT_DIR=$W/checkpoints/resume-2026-12-14
for CK in "$BEST_FLOOR" "$BEST_CEIL" "24000" "28000"; do
  SRC_BIN=/tmp/hslm/ckpt_${CK}.bin
  SRC_STATE=/tmp/hslm/ckpt_${CK}.state
  [ -e "$SRC_BIN" ] || SRC_BIN=$WS_CKPT_DIR/ckpt_${CK}.bin
  [ -e "$SRC_STATE" ] || SRC_STATE=$WS_CKPT_DIR/ckpt_${CK}.state
  if [ -e "$SRC_BIN" ] && [ -e "$SRC_STATE" ]; then
    cp "$SRC_BIN" "$SRC_STATE" "$D"/ 2>/dev/null
  fi
done

# Any other ckpt files in workspace checkpoints/ beyond these should NOT be copied
# unless they are in /tmp/hslm (workspace copies are stale from pre-reboot)

###############################################################################
# 8. Compute SHA256SUMS for the archive directory (all copied ckpts)
###############################################################################
( cd "$D" && shasum -a 256 ckpt_*.bin ckpt_*.state > SHA256SUMS ) 2>/dev/null
echo "SHA256SUMS written for $D" >> "$LOG" 2>&1

###############################################################################
# 9. Upload to HF hub (preferred per owner agreement) with rsync as fallback.
#    HF upload is fast (parallel, CDN); rsync to the datacenter host was measured
#    at ~8KB/s so ~4h for two 56MB checkpoints. If HF is unavailable, rsync
#    still works but the lock will be held for that duration.
#    Server/credentials come from env (HF_REPO, SSH_KEY, SERVER, REMOTE_DIR) or
#    are set in .env (gitignored) — never hard-coded here. If SERVER is unset
#    the script refuses to run rather than silently targeting a wrong host.
SSH_KEY="${SSH_KEY:-${HOME}/.ssh/id_ed25519_t27}"
SERVER="${SERVER:?SERVER must be set (e.g. in .env, gitignored)}"
REMOTE_DIR="${REMOTE_DIR:-hslm/final}"
HF_REPO="${HF_REPO:?HF_REPO must be set (e.g. in .env, gitignored)}"
UPLOAD_OK=0

# Try HF upload first
if command -v hf >/dev/null 2>&1; then
  HF_28000_BIN_OK=0
  HF_28000_STATE_OK=0
  for F in "$D"/*; do
    [ -e "$F" ] || continue
    BASE=$(basename "$F")
    if hf upload "$HF_REPO" "$F" "$BASE" >/dev/null 2>&1; then
      echo "$(date) HF upload OK: $BASE" >> "$LOG" 2>&1
      case "$BASE" in
        ckpt_28000.bin)  HF_28000_BIN_OK=1 ;;
        ckpt_28000.state) HF_28000_STATE_OK=1 ;;
      esac
    else
      echo "$(date) HF upload FAILED: $BASE" >> "$LOG" 2>&1
    fi
  done
  # Verify: ckpt_28000.bin and .state both uploaded OK in this run
  if [ "$HF_28000_BIN_OK" -eq 1 ] && [ "$HF_28000_STATE_OK" -eq 1 ]; then
    UPLOAD_OK=1
    echo "$(date) HF upload verified ckpt_28000.bin/.state present in $HF_REPO" >> "$LOG" 2>&1
  fi
else
  echo "$(date) hf CLI not available, falling back to rsync" >> "$LOG" 2>&1
fi

# Fallback: rsync if HF not available or verification failed
if [ "$UPLOAD_OK" -eq 0 ]; then
  echo "$(date) using rsync fallback to ${SERVER}:${REMOTE_DIR}" >> "$LOG" 2>&1
  rsync -a --partial -e "ssh -p 22023 -i ${SSH_KEY}" "$D"/ "${SERVER}:${REMOTE_DIR}/" 2>/dev/null \
    && { echo "$(date) rsync to ${SERVER}:${REMOTE_DIR} OK" >> "$LOG" 2>&1; UPLOAD_OK=1; } \
    || { echo "$(date) rsync FAILED" >> "$LOG" 2>&1; rm -rf "$LOCK" >/dev/null 2>&1; exit 1; }
fi

# 10. Verify upload: HF path -> already verified per-file in step 9 (DONE marker).
#     rsync path -> run remote sha256sum -c against the uploaded SHA256SUMS.
if [ "$UPLOAD_OK" -eq 1 ] && [ "${HF_28000_BIN_OK:-0}" -eq 1 ] && [ "${HF_28000_STATE_OK:-0}" -eq 1 ]; then
  # HF path: upload loop already confirmed ckpt_28000.bin/.state succeeded
  echo "$(date) HF upload complete and verified (ckpt_28000.bin/.state OK)" >> "$LOG" 2>&1
  touch "$DONE"
else
  # rsync path: verify remote sha256sum -c against SHA256SUMS
  ssh -p 22023 -i "${SSH_KEY}" "${SERVER}" "cd ${REMOTE_DIR} && shasum -a 256 -c SHA256SUMS" >> "$LOG" 2>&1 \
    && { echo "$(date) final ckpt_28000 copied and verified on server" >> "$LOG" 2>&1; touch "$DONE"; } \
    || { echo "$(date) remote sha check FAILED" >> "$LOG" 2>&1; }
fi