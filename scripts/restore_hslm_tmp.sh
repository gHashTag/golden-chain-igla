#!/bin/bash
# restore_hslm_tmp.sh — restore /tmp/hslm from workspace after a reboot or /tmp wipe.
# Idempotent: safe to run multiple times. Does NOT start training and does NOT
# remove any PAUSE barriers — PAUSE is owned and operated by the owner only.
# Usage: ./scripts/restore_hslm_tmp.sh
set -u
W=$HOME/golden-chain-igla-task
TMPHSLM=/tmp/hslm
STATE_DIR=$W/state

# ---- 0. Ensure /tmp/hslm exists (wiped by reboot or manually removed) ----
mkdir -p "$TMPHSLM"

# ---- 1. Restore train.tok and valid.tok (SHAs already verified against ethalon) ----
# Ethalon: train 9631d315…, valid d076d9e8…
if [ ! -e "$TMPHSLM/train.tok" ]; then
  cp "$STATE_DIR/tok/train.tok" "$TMPHSLM/train.tok"
  echo "$(date) restored train.tok to /tmp/hslm" >> "$TMPHSLM/restore.log" 2>&1
fi
if [ ! -e "$TMPHSLM/valid.tok" ]; then
  cp "$STATE_DIR/tok/valid.tok" "$TMPHSLM/valid.tok"
  echo "$(date) restored valid.tok to /tmp/hslm" >> "$TMPHSLM/restore.log" 2>&1
fi

# ---- 2. Restore train.cfg ----
if [ ! -e "$TMPHSLM/train.cfg" ]; then
  cp "$STATE_DIR/train.cfg" "$TMPHSLM/train.cfg"
  echo "$(date) restored train.cfg to /tmp/hslm" >> "$TMPHSLM/restore.log" 2>&1
fi

# ---- 3. Restore the latest checkpoint from checkpoints/ into /tmp/hslm
#     Prefer the most recent resumed checkpoint that exists in checkpoints/.
#     Order of preference: ckpt_25400 > ckpt_25300 > ckpt_25200 > ckpt_25100 > ... > ckpt_24000
#     SHA verification: only restore if the checkpoint's SHA appears in the workspace
#     manifest SHA256SUMS.txt (excluding the pre-fix volatile range 24100-24400).
for step in 25400 25300 25200 25100 25000 24900 24800 24700 24600 24500 24400 24300 24200 24100 24000; do
  BIN="$W/checkpoints/resume-2026-12-14/ckpt_${step}.bin"
  STATE="$W/checkpoints/resume-2026-12-14/ckpt_${step}.state"
  if [ -f "$BIN" ] && [ -f "$STATE" ]; then
    # Verify SHA against manifest (skip pre-fix volatile range by design)
    if grep -q "$(shasum -a 256 "$BIN" | awk '{print $1}')" "$W/checkpoints/resume-2026-12-14/SHA256SUMS.txt" 2>/dev/null; then
      cp "$BIN" "$TMPHSLM/ckpt_${step}.bin"
      cp "$STATE" "$TMPHSLM/ckpt_${step}.state"
      echo "$(date) restored ckpt_${step}.* to /tmp/hslm (SHA verified)" >> "$TMPHSLM/restore.log" 2>&1
    else
      echo "$(date) SKIP ckpt_${step}: SHA not in manifest (pre-fix volatile range or unverified)" >> "$TMPHSLM/restore.log" 2>&1
    fi
    break
  fi
done

# ---- 4. NOTES ----
# DO NOT remove or modify PAUSE files ($TMPHSLM/PAUSE or $W/state/PAUSE).
# Only the owner should create/remove PAUSE barriers.
# If /tmp/hslm was wiped (reboot), re-run this script to restore from workspace state.
# Surviving state persists in $W/state/ and checkpoints/; /tmp/hslm is volatile.

echo "$(date) /tmp/hslm restore complete" >> "$TMPHSLM/restore.log" 2>&1