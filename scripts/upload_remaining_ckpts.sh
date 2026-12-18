#!/bin/bash
# upload_remaining_ckpts.sh — upload recovered checkpoints 25400-27900 to HF hub.
# Separate from post_train.sh because post_train.done already exists.
# Usage: scripts/upload_remaining_ckpts.sh [start_step] [end_step]
set -u
W=$HOME/golden-chain-igla-task
WS=$W/checkpoints/resume-2026-12-14
HF_REPO="playra/hslm-t27-2m"
LOG=$W/receipts/upload_remaining.log
START=${1:-25400}
END=${2:-27900}

mkdir -p "$(dirname "$LOG")"
echo "$(date) === upload_remaining start (${START}..${END}) ===" >> "$LOG"

if ! command -v hf >/dev/null 2>&1; then
  echo "$(date) FATAL: hf CLI not found" >> "$LOG"
  exit 1
fi

FAIL=0
for step in $(seq "$START" 100 "$END"); do
  BIN="$WS/ckpt_${step}.bin"
  STATE="$WS/ckpt_${step}.state"
  if [ ! -e "$BIN" ] || [ ! -e "$STATE" ]; then
    echo "$(date) SKIP ckpt_${step}: missing locally" >> "$LOG"
    continue
  fi
  # Verify header magic before upload
  MAGIC=$(head -c 4 "$STATE")
  if [ "$MAGIC" != "T27S" ]; then
    echo "$(date) SKIP ckpt_${step}: bad magic '$MAGIC'" >> "$LOG"
    FAIL=$((FAIL+1))
    continue
  fi
  for F in "$BIN" "$STATE"; do
    BASE=$(basename "$F")
    if hf upload "$HF_REPO" "$F" "$BASE" >/dev/null 2>&1; then
      echo "$(date) OK   $BASE ($(stat -f %z "$F") bytes)" >> "$LOG"
    else
      echo "$(date) FAIL $BASE" >> "$LOG"
      FAIL=$((FAIL+1))
    fi
  done
done

# Upload state/ (config + archive, excluding the token corpus which is large)
if [ -f "$W/state/train.cfg" ]; then
  hf upload "$HF_REPO" "$W/state/train.cfg" "state/train.cfg" >/dev/null 2>&1 \
    && echo "$(date) OK   state/train.cfg" >> "$LOG" \
    || { echo "$(date) FAIL state/train.cfg" >> "$LOG"; FAIL=$((FAIL+1)); }
fi
for F in "$W"/state/archive/pre-fix/ckpt_24400.bin "$W"/state/archive/pre-fix/ckpt_24400.state; do
  [ -e "$F" ] || continue
  hf upload "$HF_REPO" "$F" "state/archive/pre-fix/$(basename "$F")" >/dev/null 2>&1 \
    && echo "$(date) OK   state/archive/pre-fix/$(basename "$F")" >> "$LOG" \
    || { echo "$(date) FAIL state/archive/pre-fix/$(basename "$F")" >> "$LOG"; FAIL=$((FAIL+1)); }
done

# Verify by downloading and comparing hashes for the endpoints of the range
echo "$(date) --- verifying uploaded range via HF listing ---" >> "$LOG"
for step in "$START" "$END"; do
  for ext in bin state; do
    NAME="ckpt_${step}.${ext}"
    URL="https://huggingface.co/${HF_REPO}/resolve/main/${NAME}"
    TMPF=$(mktemp)
    TOKEN=$(cat "$HOME/.cache/huggingface/token" 2>/dev/null || echo "")
    curl -sL -H "Authorization: Bearer $TOKEN" -o "$TMPF" "$URL" 2>/dev/null
    REMOTE_SHA=$(shasum -a 256 "$TMPF" 2>/dev/null | awk '{print $1}')
    LOCAL_SHA=$(shasum -a 256 "$WS/$NAME" 2>/dev/null | awk '{print $1}')
    if [ -n "$REMOTE_SHA" ] && [ "$REMOTE_SHA" = "$LOCAL_SHA" ]; then
      echo "$(date) VERIFY OK   $NAME  sha=$REMOTE_SHA" >> "$LOG"
    else
      echo "$(date) VERIFY FAIL $NAME remote=$REMOTE_SHA local=$LOCAL_SHA" >> "$LOG"
      FAIL=$((FAIL+1))
    fi
    rm -f "$TMPF"
  done
done

if [ "$FAIL" -eq 0 ]; then
  echo "$(date) === upload_remaining COMPLETE, 0 failures ===" >> "$LOG"
else
  echo "$(date) === upload_remaining COMPLETE WITH $FAIL FAILURES ===" >> "$LOG"
fi
exit "$FAIL"