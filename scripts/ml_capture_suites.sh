#!/bin/bash
# ml_capture_suites.sh -- the long capture: fixed greedy prompts (conditioning),
# content-word conditioning, and sampled stories (quality). Writes raw receipts
# into receipts/ for scripts/ml_quality.py to parse. SLOW (~15 min for 60 stories):
# run it deliberately, then scripts/ml_quality.py.
#
# Usage: scripts/ml_capture_suites.sh [stories]
set -u
W=${TRI_WS:-/Users/playra/golden-chain-igla-task}
K=${HSLM_KEEP:-/Users/playra/hslm-keep}
STORIES=${1:-60}
BIN=$K/generate_hslm_fixed
[ -x "$BIN" ] || { echo "BLOCKED: $BIN missing (build it first)" >&2; exit 1; }

run() { # $1=prompt $2=cfg
  python3 -c "import sys;open('/tmp/hslm/prompt.txt','w').write(sys.argv[1]);open('/tmp/hslm/gen.cfg','w').write(sys.argv[2])" "$1" "$2"
  (cd "$W" && "$BIN" > /dev/null 2>&1) || { echo "BLOCKED: generation failed" >&2; exit 1; }
  cat /tmp/hslm/gen_out.txt
}

echo "== ml_capture_suites: greedy prompts =="
: > "$W/receipts/gen_fixed_greedy_capture.log"
while IFS= read -r P; do
  [ -n "$P" ] || continue
  echo "--- prompt: $P ---" >> "$W/receipts/gen_fixed_greedy_capture.log"
  run "$P" "step=28000
max_new=40
seed=0
temp_milli=800" >> "$W/receipts/gen_fixed_greedy_capture.log"
done <<'PROMPTS'
Once upon a time
The little girl was very happy because
There was a brave knight who
The little girl was very happy because
She looked at the big red house
PROMPTS

echo "== ml_capture_suites: sampled stories =="
: > "$W/receipts/gen_fixed_sampled.log"
NAMES="Lily Tim Anna Tom Sue Max Emma Ben Ruby Leo"
i=0
while [ "$i" -lt "$STORIES" ]; do
  i=$((i+1))
  N=$(echo "$NAMES" | cut -d' ' -f$(( i % 10 + 1 )))
  G=$([ $((i % 3)) -eq 0 ] && echo girl || echo boy)
  P="Once upon a time, there was a little $G named $N. One day $N"
  echo "--- seed=$i prompt: $P ---" >> "$W/receipts/gen_fixed_sampled.log"
  run "$P" "step=28000
max_new=80
seed=$i
temp_milli=800" >> "$W/receipts/gen_fixed_sampled.log"
done
echo "CAPTURE DONE ($STORIES stories)"