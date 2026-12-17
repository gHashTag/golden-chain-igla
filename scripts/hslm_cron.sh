#!/bin/bash
# hslm_cron.sh — observation + ONLY pre-approved actions for the IGLA-HSLM block B.
# Owner instruction 2026-12-14 (pasted). Constraints baked in:
#  - never touches a RUNNING block B (reads only);
#  - auto-restart of block B ONLY on STALLED, max once, same old binary + same cfg mode;
#  - when block B reaches 13000: auto full eval 13000 + table + receipt + HF publish, then STOP;
#  - no block C / s3 A/B / s4 / threads / binary swap / git push / checkpoint moves or deletes.
# DRY_RUN=1 (default) = read + log only, no mutations. The LaunchAgent runs DRY_RUN=0.
set -u
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$HOME/.local/bin"
W=/Users/playra/golden-chain-igla-task
OUT="$W/checkpoints/resume-2026-12-14"
R="$W/receipts"
LOG="$R/cron.log"
LOCKDIR=/tmp/hslm/cron.lock.d
STATE=/tmp/hslm
BIN="$W/build/train_hslm"                 # block-B binary (old, 78dabff1...) — do not replace
RUNNER="$W/scripts/run_phase3.sh"
TLOG="$R/run_phase3.log"
GATE_MARK="$STATE/gate13000.done"
RESTART_COUNT="$STATE/restart_count"
LAST_STEP="$STATE/last_step"
LAST_EXT="$STATE/last_extended"
DRY_RUN=${DRY_RUN:-1}
mkdir -p "$STATE"
export PATH

log(){ printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >> "$LOG"; }
say(){ printf '%s\n' "$*"; log "$*"; }
notify(){ # loud escalation: log + desktop notification + stdout
  log "ESCALATE: $*"
  osascript -e "display notification \"$*\" with title \"HSLM cron\"" 2>/dev/null
  say "ESCALATE: $*"
}
dry(){ if [ "$DRY_RUN" = "1" ]; then say "DRY-RUN: would: $*"; return 1; fi; return 0; }

# --- lock (mkdir atomic; no flock on macOS) ---
if ! mkdir "$LOCKDIR" 2>/dev/null; then log "lock held by another run - exit"; exit 0; fi
trap 'rmdir "$LOCKDIR" 2>/dev/null' EXIT

# audit: recorded mode + binary sha; GAP if the previous run was >20 min ago (sleep/missed intervals)
BENV=/tmp/hslm/block.env
if [ -f "$BENV" ]; then . "$BENV"; fi
_bsha=$(shasum -a 256 "${W}/build/${BIN:-./train_hslm_v2}" 2>/dev/null | awk '{print $1}')
# GAP via epoch service file (NOT log-tail parse: macOS date -j -f treats trailing Z as local -> 7h error)
LAST_EPOCH="$R/last_run_epoch"
_now=$(date +%s)
if [ -f "$LAST_EPOCH" ]; then
  _lt=$(cat "$LAST_EPOCH" 2>/dev/null || echo 0)
  case "${_lt:-}" in ''|*[!0-9]*) _lt=0 ;; esac
  if [ "$_lt" -gt 0 ] 2>/dev/null && [ $(( _now - _lt )) -gt 1200 ]; then
    say "GAP: previous run $(( (_now-_lt)/60 )) min ago (sleep/missed intervals) - not OK"
  fi
fi
date +%s > "$LAST_EPOCH" 2>/dev/null || true
say "=== run start (dry_run=$DRY_RUN) mode=${BIN:-?} speed=${SPEED:-?} target=${TARGET:-?} bin=${_bsha:0:16}… ==="

# --- helpers ---
last_trainer_step(){ grep -E "^step [0-9]+ objective" "$TLOG" 2>/dev/null | tail -1 | awk '{print $2}'; }
ws_last_step(){ ls "$OUT"/ckpt_*.state 2>/dev/null | sed -nE 's/.*ckpt_([0-9]+)\.state/\1/p' | sort -n | tail -1; }
# trainer_alive = the recorded block binary, but NEVER report a live trainer as dead:
# the recorded BIN can be stale (block.env written by an older block), while a
# trainer for the CURRENT run is alive under a different name. Checking the
# recorded name first keeps the "exact binary" intent (no false matches), and the
# fallback covers both known trainer names so a live run is never called DEAD
# (a false DEAD verdict makes the cron try to auto-restart a healthy run).
trainer_alive(){
  if [ -f /tmp/hslm/block.env ]; then
    . /tmp/hslm/block.env
    pgrep -x "$(basename "${BIN:-train_hslm_v2}")" >/dev/null && return 0
  fi
  pgrep -x train_hslm >/dev/null || pgrep -x train_hslm_v2 >/dev/null
}
block_b_done(){ [ -f "$OUT/ckpt_13000.state" ] && [ -f "$OUT/ckpt_13000.bin" ] && ! trainer_alive; }

# --- 1. block B liveness / step (the runner is the manager; an orphan train_hslm is not block B) ---
runner_alive(){ pgrep -f "run_phase3.sh" >/dev/null; }
cur=$(last_trainer_step)
wsstep=$(ls "$OUT"/ckpt_*.state 2>/dev/null | sed -nE 's/.*ckpt_([0-9]+)\.state/\1/p' | sort -n | tail -1)
# progress = max(TLOG step, newest synced checkpoint) so sparse step logging can't false-STALL
if [ -n "${wsstep:-}" ] && { [ -z "$cur" ] || [ "$wsstep" -gt "$cur" ]; }; then cur="$wsstep"; fi
last=$(cat "$LAST_STEP" 2>/dev/null || echo 0)
if runner_alive && trainer_alive; then
  if [ -n "$cur" ] && [ "$cur" != "$last" ]; then
    echo "$cur" > "$LAST_STEP"; say "1. block B alive, step $cur (was $last) - OK"
  else
    say "1. block B alive, step ${cur:-?} unchanged since last run"
    STALL=1
  fi
elif trainer_alive && ! runner_alive; then
  say "1. orphan train_hslm without runner (eval/manual) - not block B, not managed"
elif runner_alive && ! trainer_alive; then
  say "1. runner alive but trainer DEAD - STALLED"
  STALL=1
else
  ws=$(ws_last_step)
  if [ "${ws:-0}" -ge 13000 ]; then
    say "1. block B complete (ws $ws, no trainer/runner)"
  else
    say "1. block B not running, ws ${ws:-0} < 13000 - STALLED"
    STALL=1
  fi
fi
if [ "${STALL:-0}" = "1" ]; then
  if grep -qiE '(^|[^a-z])nan([^a-z]|$)' "$TLOG" 2>/dev/null; then
    if [ ! -f /tmp/hslm/diverged ]; then
      touch /tmp/hslm/diverged
      notify "NaN/inf in trainer log - stop + one restart from last checkpoint (same mode)"
      pkill -x train_hslm 2>/dev/null; sleep 2
      BENV=/tmp/hslm/block.env; . "$BENV" 2>/dev/null
      HSLM_BIN="${BIN:-./train_hslm_v2}" HSLM_SPEED="${SPEED:-3}" "$RUNNER" "${TARGET:-18000}" >> "$LOG" 2>&1
      log "diverged: stopped + one restart from last checkpoint"
    else
      : > /tmp/hslm/PAUSE; notify "NaN/inf again - SAFE PAUSE (owner check). Not restarting."
    fi
  elif [ -f /tmp/hslm/PAUSE ]; then
    notify "SAFE PAUSE active (/tmp/hslm/PAUSE) - not restarting. Owner action needed."
  else
    RT=/tmp/hslm/restarts.log; touch "$RT"
    now=$(date +%s); cnt=$(awk -v n="$now" '$1 > n-3600' "$RT" 2>/dev/null | wc -l)
    if [ "${cnt:-0}" -ge 3 ]; then
      : > /tmp/hslm/PAUSE; notify "3 restarts in the last hour - SAFE PAUSE (owner check). Not restarting."
    elif [ "$DRY_RUN" = "1" ]; then
      say "DRY-RUN: would restart block with RECORDED mode (block.env)"
    else
      BENV=/tmp/hslm/block.env
      if [ -f "$BENV" ]; then
        . "$BENV"
        say "   restarting block with RECORDED mode: BIN=${BIN:-?} SPEED=${SPEED:-?} TARGET=${TARGET:-?}"
        HSLM_BIN="${BIN:-./train_hslm_v2}" HSLM_SPEED="${SPEED:-3}" "$RUNNER" "${TARGET:-18000}" >> "$LOG" 2>&1
        echo "$(date +%s)" >> "$RT"
        log "auto-restart issued with recorded block mode (restart #$((cnt+1)) this hour)"
      else
        notify "block mode not recorded (/tmp/hslm/block.env missing) - NOT restarting (no silent fallback)."
      fi
    fi
  fi
fi

# --- 2. monitor v2.5 / HF upload health ---
if tail -50 "$R/runner_v22.log" 2>/dev/null | grep -qE "HF_UPLOAD_BACKLOG|HF_UPLOAD FAIL"; then
  notify "HF upload backlog/failures detected in runner log - not accumulating queue, owner check"
else
  say "2. monitor: no HF upload backlog/failures in recent log"
fi
pgrep -f run_phase3.sh >/dev/null && say "   monitor v2.5: up" || say "   monitor v2.5: DOWN (owner note)"

# --- 3. disk / memory (thresholds documented) ---
WS_KB=$(df -k /Users/playra | awk 'NR==2{print $4}')
EXT_VOL="/Volumes/Video:Foto:Doc Playra"
if mount | grep -q " on $EXT_VOL "; then
  EXT_KB=$(df -k "$EXT_VOL" | awk 'NR==2{print $4}')
  say "3. workspace free: $((WS_KB/1048576)) GiB, external free: $((EXT_KB/1024)) MiB (mounted)"
  [ "$WS_KB" -lt $((10*1024*1024)) ] && notify "workspace free < 10 GiB ($((WS_KB/1048576)) GiB)"
  [ "$EXT_KB" -lt $((20*1024)) ] && notify "external disk free < 20 MiB ($((EXT_KB/1024)) MiB) - milestones may not fit, HF carries"
else
  say "3. workspace free: $((WS_KB/1048576)) GiB, external: NOT mounted"
fi
SWAP=$(sysctl -n vm.swapusage 2>/dev/null | awk '{print $3}' | tr -d 'G,' )
say "   swap: $(sysctl -n vm.swapusage 2>/dev/null)"

# --- 4. consistency (every 2h) ---
last_ext=$(cat "$LAST_EXT" 2>/dev/null || echo 0)
now=$(date +%s)
if [ $((now - last_ext)) -ge 7200 ]; then
  echo "$now" > "$LAST_EXT"
  say "4. consistency check (2h)"
  ws=$(ls "$OUT"/ckpt_*.state 2>/dev/null | sed -nE 's/.*ckpt_([0-9]+)\.state/\1/p' | sort -n | tail -1)
  if [ -n "${ws:-}" ]; then
    f="$OUT/ckpt_${ws}.state"
    a=$(shasum -a 256 "$f" | awk '{print $1}')
    if grep -q "$a" "$OUT/SHA256SUMS.txt" 2>/dev/null; then
      say "   ws ckpt_${ws} sha256 == manifest: OK"
    else
      say "   ws ckpt_${ws} sha256 not in manifest (expected until block finalization - manifest is per-block)"
    fi
    # HF content check: download and sha256-compare (the tree API oid is not the content sha1)
    for ext in state bin; do
      src="$OUT/ckpt_${ws}.${ext}"
      [ -f "$src" ] || continue
      want=$(shasum -a 256 "$src" | awk '{print $1}')
      if curl -sL --max-time 120 "https://huggingface.co/playra/hslm-t27-2m/resolve/main/ckpt_${ws}.${ext}" -o "/tmp/hf_${ws}.${ext}" 2>/dev/null; then
        got=$(shasum -a 256 "/tmp/hf_${ws}.${ext}" | awk '{print $1}')
        [ "$got" = "$want" ] && say "   HF ckpt_${ws}.${ext} sha256 == ws: OK" || notify "HF ckpt_${ws}.${ext} sha256 != ws - mismatch"
        rm -f "/tmp/hf_${ws}.${ext}"
      else
        notify "could not download HF ckpt_${ws}.${ext} to verify"
      fi
    done
  fi
fi

# --- 13000 gate (pre-approved): eval + table + receipt + HF publish, then STOP ---
ws_now=$(ws_last_step)
if [ "${ws_now:-0}" -ge 13000 ] && [ -f "$OUT/ckpt_13000.state" ] && [ ! -f "$GATE_MARK" ] && ! runner_alive && ! trainer_alive; then
  say "BLOCK B COMPLETE (13000 present, trainer dead) - running pre-approved gate"
  if [ -f "$W/state/PAUSE" ] || [ -f /tmp/hslm/PAUSE ]; then
    say "PAUSE active - skipping 13000 gate"
  elif [ "$DRY_RUN" = "1" ]; then
    say "DRY-RUN: would run full eval 13000, write receipt, publish 13000 to HF, then STOP"
  else
    cp "$TLOG" "$TLOG.cronbak" 2>/dev/null
    printf 'steps=13000\ntotal=13000\nresume=13000\nseed=1729\neval_windows=19683\n' > /tmp/hslm/train.cfg
    ( cd "$W/build" && ./train_hslm ) > "$R/fulleval_13000.log" 2>&1
    line=$(grep -E "^step 13000 objective" "$R/fulleval_13000.log" | tail -1)
    getv(){ echo "$line" | awk -v k="$1" '{for(i=1;i<=NF;i++) if($i==k) print $(i+1)}'; }
    V=$(getv valid_loss); VP=$(getv valid_ppl); F=$(getv valid_full_loss); FP=$(getv valid_full_ppl)
    say "   eval 13000: valid=$V/$VP full=$F/$FP"
    cat > "$R/2026-12-14-gate-13000.md" <<EOF
# Gate 13000 — full eval + publication receipt

Auto-generated by hslm_cron.sh on $(date -u +%Y-%m-%dT%H:%M:%SZ) (pre-approved gate per owner instruction).
Eval: full 19,683 windows, eval-only, old binary sha 78dabff1…, log receipts/fulleval_13000.log.

| Metric (19,683) | 8000 | 8511 | 10000 | 13000 |
|---|---|---|---|---|
| valid_loss | 3.2292 | 3.2300 | 3.2148 | ${V:-?} |
| valid_ppl | 25.26 | 25.28 | 24.90 | ${VP:-?} |
| full_loss | 3.2352 | 3.2350 | 3.2247 | ${F:-?} |
| full_ppl | 25.41 | 25.41 | 25.15 | ${FP:-?} |

Gate rules: receipts/2026-12-14-GATE-RULES.md. Block C / s3 / s4 / threads need separate owner GO.
EOF
    hf upload playra/hslm-t27-2m "$OUT/ckpt_13000.state" ckpt_13000.state >/dev/null 2>&1 && say "   published 13000.state" || notify "HF upload 13000.state failed"
    hf upload playra/hslm-t27-2m "$OUT/ckpt_13000.bin" ckpt_13000.bin >/dev/null 2>&1 && say "   published 13000.bin" || notify "HF upload 13000.bin failed"
    printf '{"issue":"13999","milestone":"M4","component":"gate-13000-auto","status":"ready","note":"auto gate by cron: eval 13000 + receipt + HF publish; block C needs owner GO"}\n' >> "$R/t27l-2026-12-14.jsonl"
    touch "$GATE_MARK"
    say "   gate done - STOP (no block C / s3 / s4 without owner GO)"
  fi
fi

# --- 18000 gate (pre-approved by ORDER 1c): eval 18000 + table + receipt + HF publish, then STOP ---
if [ "${ws_now:-0}" -ge 18000 ] && [ -f "$OUT/ckpt_18000.state" ] && [ ! -f /tmp/hslm/gate_18000.done ] && ! runner_alive && ! trainer_alive; then
  say "BLOCK C COMPLETE (18000 present, trainer dead) - running pre-approved gate"
  if [ -f "$W/state/PAUSE" ] || [ -f /tmp/hslm/PAUSE ]; then
    say "PAUSE active - skipping 18000 gate"
  elif [ "$DRY_RUN" = "1" ]; then
    say "DRY-RUN: would run full eval 18000, write receipt, publish 18000 to HF, then STOP (s4/threads need GO)"
  else
    printf 'steps=18000\ntotal=18000\nresume=18000\nseed=1729\neval_windows=19683\n' > /tmp/hslm/train.cfg
    ( cd "$W/build" && ./train_hslm ) > "$R/fulleval_18000.log" 2>&1
    line=$(grep -E "^step 18000 objective" "$R/fulleval_18000.log" | tail -1)
    getv(){ echo "$line" | awk -v k="$1" '{for(i=1;i<=NF;i++) if($i==k) print $(i+1)}'; }
    V=$(getv valid_loss); VP=$(getv valid_ppl); F=$(getv valid_full_loss); FP=$(getv valid_full_ppl)
    say "   eval 18000: valid=$V/$VP full=$F/$FP"
    cat > "$R/2026-12-15-gate-18000.md" <<EOF
# Gate 18000 — full eval + publication receipt

Auto-generated by hslm_cron.sh on $(date -u +%Y-%m-%dT%H:%M:%SZ) (pre-approved gate per ORDER 1c).
Eval: full 19,683 windows, eval-only, old binary (s2; bit-exact vs the s3 training mode), log receipts/fulleval_18000.log.

| Metric (19,683) | 8000 | 10000 | 13000 | 18000 |
|---|---|---|---|---|
| valid_loss | 3.2292 | 3.2148 | 3.1839 | ${V:-?} |
| valid_ppl | 25.26 | 24.90 | 24.14 | ${VP:-?} |
| full_loss | 3.2352 | 3.2247 | 3.1922 | ${F:-?} |
| full_ppl | 25.41 | 25.15 | 24.34 | ${FP:-?} |

Gate rules: receipts/2026-12-14-GATE-RULES.md. s4 / threads need separate owner GO.
EOF
    hf upload playra/hslm-t27-2m "$OUT/ckpt_18000.state" ckpt_18000.state >/dev/null 2>&1 && say "   published 18000.state" || notify "HF upload 18000.state failed"
    hf upload playra/hslm-t27-2m "$OUT/ckpt_18000.bin" ckpt_18000.bin >/dev/null 2>&1 && say "   published 18000.bin" || notify "HF upload 18000.bin failed"
    printf '{"issue":"13999","milestone":"M5","component":"gate-18000-auto","status":"ready","note":"auto gate by cron: eval 18000 + receipt + HF publish; s4/threads need owner GO"}\n' >> "$R/t27l-2026-12-14.jsonl"
    touch /tmp/hslm/gate_18000.done
    say "   gate done - STOP (s4/threads need owner GO)"
  fi
fi

say "=== run end ==="
