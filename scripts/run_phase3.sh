#!/bin/bash
# Runner v2.4 — Phase 3 block (8511 -> TARGET). Owner GO conditions 2026-12-14:
#   1. external disk: MILESTONE checkpoints only (10000, 13000, 18000), preflight free-space
#      check before every milestone copy; if a milestone does not fit -> STOP trainer,
#      flag STOP_EXTSPACE, ask the owner. No partial copies (tmp name + mv).
#   2. auto-resume with verification (T27S magic + nparam 2130138 + sha in manifest),
#      trainer detached in a NEW SESSION via os.setsid() (detach_launch.py).
#   3. per-checkpoint HF upload (HF_UPLOAD=1): every save lands on the Hub with sha,
#      so HF + API check is the durability instance per save (owner 2026-12-14).
#   4. stop conditions (named): NaN/inf loss; train_loss_last27 > 3.40 on two
#      consecutive eval prints; workspace SHA MISMATCH after one retry; io_fail != 0;
#      trainer rc != 0. HF upload failures log HF_UPLOAD_FAIL but never stop training
#      (workspace is primary; ext optional; HF failures are reported, not fatal).
#   5. v2 fix: trainer detection/kill matches train_hslm AND train_hslm_v2 (and the
#      recorded HSLM_BIN), so the v2 block isn't a false negative (same class as the
#      cron trainer_alive fix). No behaviour change for the old train_hslm block.
# Usage: run_phase3.sh <target_step>   (default 10000)
set -u
export PATH="$HOME/.local/bin:$PATH"
HF_UPLOAD=${HF_UPLOAD:-0}
HF_EVERY=1          # per-save upload every N steps (5 = every 500; milestones always)
HF_FAIL_MAX=3       # consecutive per-save failures before backing off (loud)
HF_FAIL_STREAK=0
W=/Users/playra/golden-chain-igla-task
OUT="$W/checkpoints/resume-2026-12-14"
EXT="/Volumes/Video:Foto:Doc Playra/Mac-code-backup-playra-20261210/hslm-checkpoints-2026-12-14"
FLAGS="$W/receipts/flags"
TLOG="$W/receipts/run_phase3.log"
RL="$W/receipts/runner_v22.log"
TARGET="${1:-10000}"
MILES=" 10000 13000 18000 "
NPARAM_EXPECT=2130138
LOSS_STOP=3.40
MIN_EXT_KIB=122880  # 120 MiB: must cover a milestone PAIR (53.5 MiB x 2 across the phase) + margin (owner correction 2026-12-14)
mkdir -p "$OUT" "$FLAGS" 2>/dev/null
rm -f "$FLAGS"/STOP_* 2>/dev/null
# safe-pause: refuses to start while a PAUSE marker exists (persistent state/ or /tmp/hslm)
for _pd in "$W/state" /tmp/hslm; do
  if [ -f "$_pd/PAUSE" ]; then
    echo "[$(date +%H:%M:%S)] PAUSE active ($_pd/PAUSE) - not starting training" >> "$RL"
    exit 1
  fi
done

log(){ echo "[$(date +%H:%M:%S)] $*" >> "$RL"; }

# trainer helpers: match BOTH train_hslm and train_hslm_v2 (and recorded BIN) so the
# runner doesn't false-negative on the v2 block (same class as the cron trainer_alive fix)
TRAIN_BIN="${HSLM_BIN:-./train_hslm}"
trainer_alive(){ pgrep -x "$(basename "$TRAIN_BIN")" >/dev/null || pgrep -x train_hslm >/dev/null || pgrep -x train_hslm_v2 >/dev/null; }
trainer_pkill(){ pkill -x "$(basename "$TRAIN_BIN")" 2>/dev/null; pkill -x train_hslm 2>/dev/null; pkill -x train_hslm_v2 2>/dev/null; }

stop_run(){ # $1 = reason flag name
  log "STOP REQUESTED: $1 - killing trainer"
  touch "$FLAGS/$1"
  trainer_pkill
  sleep 2
  pkill -9 -x "$(basename "$TRAIN_BIN")" 2>/dev/null
  pkill -9 -x train_hslm 2>/dev/null
  pkill -9 -x train_hslm_v2 2>/dev/null
}

# --- 1. verified auto-resume (same rule as v2.1) ---
valid_step(){
  f="$1"
  [ -f "$f" ] || return 1
  [ "$(head -c 4 "$f")" = "T27S" ] || { log "reject $(basename "$f"): bad magic"; return 1; }
  np=$(xxd -s 12 -l 4 -e "$f" 2>/dev/null | awk '{print $2}'); np=$((16#$np))
  [ "$np" -eq "$NPARAM_EXPECT" ] || { log "reject $(basename "$f"): nparam $np"; return 1; }
  s=$(basename "$f" | sed -E 's/ckpt_([0-9]+)\.state/\1/')
  case "$s" in ''|*[!0-9]*) return 1;; esac
  if [ -f "$OUT/SHA256SUMS.txt" ]; then
    h=$(shasum -a 256 "$f" | awk '{print $1}')
    grep -q "$h" "$OUT/SHA256SUMS.txt" 2>/dev/null || { log "reject $(basename "$f"): sha not in ws manifest"; return 1; }
  fi
  echo "$s"
}
NEWEST=0
for d in "$OUT" /tmp/hslm; do
  for f in "$d"/ckpt_*.state; do
    s=$(valid_step "$f") || continue
    [ -z "$s" ] && continue
    [ "$s" -gt "$NEWEST" ] && NEWEST=$s
  done
done
[ "$NEWEST" -eq 0 ] && { log "ABORT: no verified checkpoint"; exit 1; }
[ "$NEWEST" -ge "$TARGET" ] && { log "ABORT: already at/above target ($NEWEST >= $TARGET)"; exit 0; }
log "block: verified resume $NEWEST -> $TARGET"

cat > /tmp/hslm/train.cfg <<EOF
steps=$TARGET
total=$TARGET
resume=$NEWEST
seed=1729
eval_windows=243
eval_every=250
ckpt_every=100
profile=1
speed=${HSLM_SPEED:-2}
synth=0
EOF
log "cfg: $(tr '\n' ' ' < /tmp/hslm/train.cfg)"

# --- 2. launch (attach if alive, else new session) ---
if trainer_alive; then
  log "trainer already running - attaching monitor"
else
  /usr/bin/python3 "$W/scripts/detach_launch.py" "$W/build" "$TLOG" "${HSLM_BIN:-./train_hslm}" >> "$RL" 2>&1
  sleep 3
  trainer_alive && log "trainer launched (new session)" || { log "TRAINER_LAUNCH_FAILED"; exit 1; }
fi

sync_ws(){ # workspace copy + verify; SHA failure after retry -> STOP
  f="$1"; b=$(basename "$f")
  cp -p "$f" "$OUT/$b.tmp1" 2>/dev/null && mv "$OUT/$b.tmp1" "$OUT/$b" || { log "ws WRITE ERROR $b"; stop_run STOP_SHA; return 1; }
  a=$(shasum -a 256 "$f" | awk '{print $1}'); c=$(shasum -a 256 "$OUT/$b" | awk '{print $1}')
  if [ "$a" != "$c" ]; then
    sleep 2; cp -p "$f" "$OUT/$b"
    c=$(shasum -a 256 "$OUT/$b" | awk '{print $1}')
    [ "$a" != "$c" ] && { log "ws $b SHA MISMATCH after retry"; stop_run STOP_SHA; return 1; }
  fi
  log "ws  $b sha OK"
  if [ "${HF_UPLOAD:-1}" = "1" ]; then
    _step=$(echo "$b" | sed -nE 's/ckpt_([0-9]+)\..*/\1/p')
    _mile=0; case " $MILES " in *" ${_step} "*) _mile=1;; esac
    if [ "$_mile" = "1" ]; then
      if command -v hf >/dev/null 2>&1 && hf upload playra/hslm-t27-2m "$OUT/$b" "$b" >/dev/null 2>&1; then
        HF_FAIL_STREAK=0; log "hf  $b uploaded (milestone, per-save durability)"
      else
        HF_FAIL_STREAK=$((HF_FAIL_STREAK+1)); touch "$FLAGS/HF_UPLOAD_FAIL"
        log "HF_UPLOAD FAIL (milestone $b, streak $HF_FAIL_STREAK) - LOUD: milestone upload failing"
      fi
    elif [ "$HF_FAIL_STREAK" -lt "${HF_FAIL_MAX:-3}" ] && [ -n "${_step:-}" ] && [ $(( _step % ${HF_EVERY:-1} )) -eq 0 ]; then
      if command -v hf >/dev/null 2>&1 && hf upload playra/hslm-t27-2m "$OUT/$b" "$b" >/dev/null 2>&1; then
        HF_FAIL_STREAK=0; log "hf  $b uploaded (per-save durability)"
      else
        HF_FAIL_STREAK=$((HF_FAIL_STREAK+1)); touch "$FLAGS/HF_UPLOAD_FAIL"
        log "HF_UPLOAD FAIL $b (streak $HF_FAIL_STREAK/$HF_FAIL_MAX) - loud, backing off per-save uploads"
      fi
    else
      log "HF_UPLOAD_BACKOFF streak=$HF_FAIL_STREAK - skipping per-save $b (milestones still attempted)"
    fi
  fi
}

EXT_VOL="/Volumes/Video:Foto:Doc Playra"
EXT_DISK_OK(){
  # mount check on the VOLUME root (EXT is a subdir; the mount point is the volume root)
  mount | grep -q " on $EXT_VOL " || return 1
  [ -d "$EXT" ] || return 1
  return 0
}
# false-dir check: a /Volumes/<name> created on the internal SSD while the disk was
# absent is NOT a backup - note it and never write there (no deletion without GO)
if [ -d "$EXT" ] && ! EXT_DISK_OK; then
  log "EXT_FAKE_DIR: $EXT exists but the volume is not mounted - NOT a backup, not written to"
  echo "[$(date)] EXT_FAKE_DIR noted: $EXT (not mounted, not a backup)" >> "$W/receipts/EXT_FAKE_DIR_NOTED.txt"
fi
sync_ext_milestone(){ # milestones only; per owner plan change 2026-12-14 durability = HF
  # (API-verified upload); external disk = optional THIRD copy when mounted.
  # Absence/space/mismatch here never kills the trainer: HF remains the durable copy.
  f="$1"; b=$(basename "$f"); step=$(echo "$b" | sed -E 's/ckpt_([0-9]+)\..*/\1/')
  case "$MILES" in *" $step "*) ;; *) return 0;; esac
  if ! EXT_DISK_OK; then
    log "EXT_DISK_ABSENT for $b - no external copy (HF carries durability per plan change; trainer continues)"
    touch "$FLAGS/STOP_EXTSPACE"
    return 0
  fi
  av=$(df -k "$EXT" | tail -1 | awk '{print $4}')
  if [ "$av" -lt "$MIN_EXT_KIB" ]; then
    log "EXT_NOSPACE for $b (avail ${av}KiB < $MIN_EXT_KIB) - skipped, HF carries it"
    return 0
  fi
  cp -p "$OUT/$b" "$EXT/$b.tmp2" 2>/dev/null && mv "$EXT/$b.tmp2" "$EXT/$b" || { log "ext WRITE ERROR $b - skipped"; return 0; }
  a=$(shasum -a 256 "$OUT/$b" | awk '{print $1}'); e=$(shasum -a 256 "$EXT/$b" | awk '{print $1}')
  if [ "$a" = "$e" ]; then log "ext $b sha OK (milestone, third copy)"; else log "ext $b SHA MISMATCH - copy discarded, HF intact"; rm -f "$EXT/$b"; touch "$FLAGS/EXT_SHA_MISMATCH"; fi
  return 0
}

# --- 3. monitor loop ---
while trainer_alive; do
  # stop conditions from the trainer log
  if grep -qE "loss (nan|inf|-nan)|ppl (nan|inf|-nan)" "$TLOG" 2>/dev/null; then
    log "STOP: NaN/inf in loss"; stop_run STOP_NANINF; break
  fi
  bad=$(grep -oE "train_loss_last27 [0-9.]+" "$TLOG" 2>/dev/null | awk '{print $2}' | tail -2 | awk -v t="$LOSS_STOP" '$1>t' | wc -l | tr -d ' ')
  if [ "${bad:-0}" -ge 2 ]; then
    log "STOP: train_loss_last27 > $LOSS_STOP twice consecutively"; stop_run STOP_LOSS; break
  fi
  for f in /tmp/hslm/ckpt_*.state /tmp/hslm/ckpt_*.bin; do
    [ -f "$f" ] || continue
    b=$(basename "$f")
    if [ ! -f "$OUT/$b" ] || [ "$f" -nt "$OUT/$b" ]; then sync_ws "$f" || break 2; sync_ext_milestone "$f" || break 2; fi
  done
  ls "$FLAGS"/STOP_* >/dev/null 2>&1 && break
  sleep 60
done

# --- 4. finalize ---
sleep 3
for f in /tmp/hslm/ckpt_*.state /tmp/hslm/ckpt_*.bin; do
  [ -f "$f" ] || continue
  b=$(basename "$f")
  [ ! -f "$OUT/$b" ] && sync_ws "$f"
done
( cd "$OUT" && shasum -a 256 ckpt_*.state ckpt_*.bin > SHA256SUMS.txt 2>/dev/null )
rc_line=$(grep -oE "done steps [0-9]+ .*io_fail [0-9]+ rc [0-9-]+" "$TLOG" 2>/dev/null | tail -1)
log "trainer finished: ${rc_line:-<no done line>}"
echo "$rc_line" | grep -q "io_fail 0 rc 0" || { log "BAD RC/io_fail - flagging"; touch "$FLAGS/STOP_BADRC"; }
ls "$FLAGS"/STOP_* >/dev/null 2>&1 && log "FLAGS PRESENT: $(ls "$FLAGS" | tr '\n' ' ')" || log "no stop flags - clean block"
echo "RUNNER_V22_DONE $(date +%H:%M:%S)" >> "$RL"
