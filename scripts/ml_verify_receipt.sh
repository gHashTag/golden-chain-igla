#!/bin/bash
# ml_verify_receipt.sh -- collect the measured verification numbers into
# receipts/ml_verification.env. Every value here comes from a MEASUREMENT that
# this script re-derives at run time (the eval binary is actually re-run; the
# generation suites are parsed, never typed in). gen_readme.sh sources this file
# and FAILS CLOSED if a key is missing, so README cannot quote an unmeasured claim.
#
# Usage: scripts/ml_verify_receipt.sh
# Output: receipts/ml_verification.env (+ prints each key=value)
set -u
W=${TRI_WS:-/Users/playra/golden-chain-igla-task}
K=/Users/playra/hslm-keep
GEN=$K/generate_hslm_fixed
EVAL=$K/eval_hslm_pos
OUT=$W/receipts/ml_verification.env
mkdir -p "$W/receipts"

fail() { echo "BLOCKED: $*" >&2; exit 1; }

# --- the eval binary and its sources must be present -------------------------
[ -x "$EVAL" ] || fail "eval binary missing: $EVAL"
[ -f "$K/valid.tok" ] || fail "valid.tok missing"
[ -f /tmp/hslm/ckpt_28000.state ] || fail "ckpt_28000.state missing (restore via scripts/restore_hslm_tmp.sh)"
cp "$K/valid.tok" /tmp/hslm/valid.tok
cp "$K/ckpt_28000.bin" /tmp/hslm/ckpt_28000.bin
cp "$K/ckpt_28000.state" /tmp/hslm/ckpt_28000.state

# --- measurement 1: the eval, re-run now (no cached numbers) ------------------
printf 'step=28000\nwindows=243\n' > /tmp/hslm/eval.cfg
EV=$(cd "$W" && "$EVAL" 2>/dev/null) || fail "eval binary failed"
echo "$EV" > "$W/receipts/eval_28000_receipt.txt"
LAST_LOSS=$(awk '{for(i=1;i<=NF;i++) if($i=="last_loss") print $(i+1)}' <<<"$EV")
FULL_LOSS=$(awk '{for(i=1;i<=NF;i++) if($i=="full_loss") print $(i+1)}' <<<"$EV")
EVAL_WINDOWS=$(awk '{for(i=1;i<=NF;i++) if($i=="windows") print $(i+1)}' <<<"$EV")
[ -n "$LAST_LOSS" ] || fail "eval printed no last_loss"

# --- measurement 2: shuffled-context control, re-run now ---------------------
python3 - "$K/valid.tok" <<'PY' || fail "shuffle build failed"
import sys, struct, random
raw = open(sys.argv[1],'rb').read()
n = struct.unpack('<I', raw[8:12])[0]
toks = list(struct.unpack('<%dH' % n, raw[12:12+2*n]))
for s in range(0, len(toks) - 27, 28):
    blk = toks[s:s+28]; random.Random(1729 + s).shuffle(blk); toks[s:s+28] = blk
with open('/tmp/hslm/valid_win_shuf.tok','wb') as f:
    f.write(raw[:12]); f.write(struct.pack('<%dH' % len(toks), *toks))
PY
cp /tmp/hslm/valid_win_shuf.tok /tmp/hslm/valid.tok
EVS=$(cd "$W" && "$EVAL" 2>/dev/null) || fail "shuffled eval failed"
SHUF_LOSS=$(awk '{for(i=1;i<=NF;i++) if($i=="last_loss") print $(i+1)}' <<<"$EVS")
echo "$EVS" > "$W/receipts/eval_28000_shuffled_receipt.txt"
cp "$K/valid.tok" /tmp/hslm/valid.tok
[ -n "$SHUF_LOSS" ] || fail "shuffled eval printed no last_loss"

# --- measurement 3: the greedy prompts (unique per prompt) --------------------
[ -x "$GEN" ] || fail "generate binary missing: $GEN"
PROMPTS='Once upon a time
The little girl was very happy because
There was a brave knight who
The dog ran into the garden and'
: > "$W/receipts/gen_fixed_greedy_receipt.txt"
CONTS=""
while IFS= read -r P; do
  [ -n "$P" ] || continue
  python3 -c "import sys;open('/tmp/hslm/prompt.txt','w').write(sys.argv[1])" "$P"
  printf 'step=28000\nmax_new=40\nseed=0\ntemp_milli=800\n' > /tmp/hslm/gen.cfg
  (cd "$W" && "$GEN" >/dev/null 2>&1) || fail "generation failed for prompt: $P"
  cat /tmp/hslm/gen_out.txt >> "$W/receipts/gen_fixed_greedy_receipt.txt"
  C=$(sed -n '/---decoded---/,$p' /tmp/hslm/gen_out.txt | tail -n +2)
  CONTS="$CONTS$C"$'\n'
done <<< "$PROMPTS"
UNIQ=$(awk 'NF' <<<"$CONTS" | sort -u | wc -l | tr -d ' ')
NPROMPT=$(awk 'NF' <<<"$CONTS" | wc -l | tr -d ' ')
[ "$UNIQ" = "$NPROMPT" ] || fail "prompt conditioning broken: $UNIQ unique of $NPROMPT"

# --- measurement 4: sampled determinism (same seed twice) ---------------------
P="Once upon a time, there was a girl named Lily. Lily"
python3 -c "import sys;open('/tmp/hslm/prompt.txt','w').write(sys.argv[1])" "$P"
printf 'step=28000\nmax_new=30\nseed=42\ntemp_milli=800\n' > /tmp/hslm/gen.cfg
(cd "$W" && "$GEN" >/dev/null 2>&1) || fail "sampled run failed"
H1=$(awk '/^ids /{print $2}' /tmp/hslm/gen_out.txt | md5 | cut -c1-16)
T1=$(awk '/gen_secs_ms/{for(i=1;i<=NF;i++) if($i=="gen_secs_ms") print $(i+1)}' /tmp/hslm/gen_out.txt)
(cd "$W" && "$GEN" >/dev/null 2>&1) || fail "sampled rerun failed"
H2=$(awk '/^ids /{print $2}' /tmp/hslm/gen_out.txt | md5 | cut -c1-16)
[ "$H1" = "$H2" ] || fail "sampling not deterministic: $H1 vs $H2"
[ "$T1" -gt 0 ] 2>/dev/null || fail "sampling made no forward progress (gen_secs_ms=$T1)"

# --- emit the env (measured only) ---------------------------------------------
{
  echo "# receipts/ml_verification.env -- MEASURED by scripts/ml_verify_receipt.sh; never hand-edited"
  echo "# re-derive with: scripts/ml_verify_receipt.sh"
  echo "ML_STEP=28000"
  echo "ML_EVAL_WINDOWS=$EVAL_WINDOWS"
  echo "ML_LAST_LOSS=$LAST_LOSS"
  echo "ML_FULL_LOSS=$FULL_LOSS"
  echo "ML_SHUFFLED_LAST_LOSS=$SHUF_LOSS"
  echo "ML_UNIQUE_PROMPT_CONTINUATIONS=$UNIQ"
  echo "ML_PROMPT_COUNT=$NPROMPT"
  echo "ML_SAMPLE_FORWARD_MS=$T1"
  echo "ML_SAMPLE_DET_HASH=$H1"
} > "$OUT"
echo "OK: wrote $OUT"
cat "$OUT"