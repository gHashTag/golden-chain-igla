#!/bin/bash
# Runner v2 — owner requirements 2026-12-14:
#   1. external-disk copy after EVERY checkpoint save, sha256-verified immediately;
#   2. setsid trainer that survives monitor death; re-running this script re-attaches;
#   3. auto-resume: finds the newest ckpt_<step>.state across /tmp, workspace, external disk.
# Phase bounds stay in the cfg written below (steps=8511). Stop conditions per owner:
# NaN/inf loss, eval regression twice in a row, disk < 10 GB — enforced by the reporting loop, not here.
set -u
W=/Users/playra/golden-chain-igla-task
OUT="$W/checkpoints/resume-2026-12-14"
EXT="/Volumes/Video:Foto:Doc Playra/Mac-code-backup-playra-20261210/hslm-checkpoints-2026-12-14"
TLOG="$W/receipts/run_phase2.log"
RL="$W/receipts/runner_v2.log"
mkdir -p "$OUT" "$EXT" 2>/dev/null
# safe-pause: refuses to launch if a PAUSE marker exists anywhere (persistent state/ or /tmp/hslm)
if [ -f "$W/state/PAUSE" ] || [ -f /tmp/hslm/PAUSE ]; then
  echo "2026-12-17T14:07:08Z PAUSE active - launch aborted" >> "$RL"
  exit 1
fi

log(){ echo "[$(date +%H:%M:%S)] $*" >> "$RL"; }

# --- 1. auto-resume: newest VERIFIED checkpoint across all three locations ---
# Owner rule 2026-12-14: a candidate must pass (a) header check - magic T27S and
# nparam == 2130138 at header bytes 12..15; (b) sha256 must be listed in a manifest
# (workspace SHA256SUMS.txt or external SHA256SUMS-EXTERNAL.txt) when that manifest
# exists. Mismatch -> candidate rejected, older one tried; none valid -> ABORT, no
# blind resume. seed is runner-controlled (cfg written here, always 1729); run
# continuity is guarded by the loader's FNV digest over 3*NPARAM f64.
NPARAM_EXPECT=2130138
valid_step(){ # $1 = file -> echoes step if valid
  f="$1"
  [ -f "$f" ] || return 1
  [ "$(head -c 4 "$f")" = "T27S" ] || { log "reject $(basename "$f"): bad magic"; return 1; }
  np=$(xxd -s 12 -l 4 -e "$f" 2>/dev/null | awk '{print $2}'); np=$((16#$np))
  [ "$np" -eq "$NPARAM_EXPECT" ] || { log "reject $(basename "$f"): nparam $np != $NPARAM_EXPECT"; return 1; }
  s=$(basename "$f" | sed -E 's/ckpt_([0-9]+)\.state/\1/')
  case "$s" in ''|*[!0-9]*) return 1;; esac
  m1="$OUT/SHA256SUMS.txt"; m2="$EXT/SHA256SUMS-EXTERNAL.txt"
  if [ -f "$m1" ] || [ -f "$m2" ]; then
    h=$(shasum -a 256 "$f" | awk '{print $1}')
    grep -q "$h" "$m1" 2>/dev/null || grep -q "$h" "$m2" 2>/dev/null || { log "reject $(basename "$f"): sha not in manifest"; return 1; }
  fi
  echo "$s"
}
NEWEST=0
for d in "$OUT" /tmp/hslm "$EXT"; do
  for f in "$d"/ckpt_*.state; do
    s=$(valid_step "$f") || continue
    [ -z "$s" ] && continue
    [ "$s" -gt "$NEWEST" ] && NEWEST=$s
  done
done
[ "$NEWEST" -eq 0 ] && { log "ABORT: no verified checkpoint to resume from"; exit 1; }
log "auto-resume from verified step $NEWEST (target 8511)"

# --- 2. cfg (phase 2 bounds; cheap evals mid-run, full eval runs separately at phase end) ---
cat > /tmp/hslm/train.cfg <<EOF
steps=8511
total=8511
resume=$NEWEST
seed=1729
eval_windows=243
eval_every=250
ckpt_every=100
profile=1
EOF
log "cfg: $(tr '\n' ' ' < /tmp/hslm/train.cfg)"

# --- 3. launch trainer detached (survives this script); or attach to a live one ---
if pgrep -x train_hslm >/dev/null; then
  log "trainer already running - attaching monitor"
else
  # macOS has no setsid binary; os.setsid() via python fork gives a real new session
  /usr/bin/python3 "$W/scripts/detach_launch.py" "$W/build" "$TLOG" ./train_hslm >> "$RL" 2>&1
  sleep 3
  if pgrep -x train_hslm >/dev/null; then log "trainer launched (new session, detached)"; else log "TRAINER_LAUNCH_FAILED"; exit 1; fi
fi

sync_one(){
  f="$1"; b=$(basename "$f")
  cp -p "$f" "$OUT/$b.tmp1" 2>/dev/null && mv "$OUT/$b.tmp1" "$OUT/$b"
  a=$(shasum -a 256 "$f" 2>/dev/null | awk '{print $1}')
  c=$(shasum -a 256 "$OUT/$b" 2>/dev/null | awk '{print $1}')
  [ -z "$a" ] && return 0
  if [ "$a" = "$c" ]; then log "ws  $b sha OK"; else log "ws  $b SHA MISMATCH - retrying"; sleep 2; cp -p "$f" "$OUT/$b"; fi
  if mkdir -p "$EXT" 2>/dev/null; then
    cp -p "$OUT/$b" "$EXT/$b.tmp2" 2>/dev/null && mv "$EXT/$b.tmp2" "$EXT/$b"
    e=$(shasum -a 256 "$EXT/$b" 2>/dev/null | awk '{print $1}')
    if [ "$a" = "$e" ]; then log "ext $b sha OK"; else log "ext $b SHA MISMATCH"; fi
  else
    log "ext copy skipped (disk unavailable)"
  fi
}

# --- 4. monitor loop: sync+verify every new checkpoint every 60 s ---
while pgrep -x train_hslm >/dev/null; do
  for f in /tmp/hslm/ckpt_*.state /tmp/hslm/ckpt_*.bin; do
    [ -f "$f" ] || continue
    b=$(basename "$f")
    if [ ! -f "$OUT/$b" ] || [ "$f" -nt "$OUT/$b" ]; then sync_one "$f"; fi
  done
  sleep 60
done

# --- 5. trainer exited: final sync + manifests (idempotent; safe to re-run) ---
sleep 3
for f in /tmp/hslm/ckpt_*.state /tmp/hslm/ckpt_*.bin; do
  [ -f "$f" ] || continue
  b=$(basename "$f")
  [ ! -f "$OUT/$b" ] && sync_one "$f"
done
( cd "$OUT" && shasum -a 256 ckpt_*.state ckpt_*.bin > SHA256SUMS.txt 2>/dev/null )
( cd "$EXT" && shasum -a 256 ckpt_*.state ckpt_*.bin > SHA256SUMS-EXTERNAL.txt 2>/dev/null )
log "trainer exited; manifests written (ws + ext)"
grep -E "done steps|TRAIN_RC|maximum resident" "$TLOG" | tail -3 >> "$RL" 2>/dev/null
echo "RUNNER_V2_DONE $(date +%H:%M:%S)" >> "$RL"
