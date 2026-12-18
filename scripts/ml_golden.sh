#!/bin/bash
# ml_golden.sh -- regression hashes of the greedy outputs. Run before every commit
# that touches the generator spec, the harness, or the checkpoint set.
#
#   scripts/ml_golden.sh --record   # write the golden file (first time only)
#   scripts/ml_golden.sh            # compare; exit 1 on any drift
#
# The hash covers the IDS of the generation (prompt + continuation), not the
# prose receipt, so a timing change cannot fake a pass and a token change cannot
# hide.
set -u
W=${TRI_WS:-/Users/playra/golden-chain-igla-task}
BIN=${GEN_BIN:-/Users/playra/hslm-keep/generate_hslm_fixed}
GOLD="$W/receipts/ml_golden.txt"
MODE=${1:---check}

PROMPTS='
Once upon a time
The little girl was very happy because
There was a brave knight who
She looked at the big red house
The farmer had three brown cows
'
[ -x "$BIN" ] || { echo "BLOCKED: $BIN missing" >&2; exit 1; }

compute() {
  local lines=""
  while IFS= read -r P; do
    [ -n "$P" ] || continue
    python3 -c "import sys;open('/tmp/hslm/prompt.txt','w').write(sys.argv[1])" "$P"
    printf 'step=28000\nmax_new=40\nseed=0\ntemp_milli=800\n' > /tmp/hslm/gen.cfg
    (cd "$W" && "$BIN" > /dev/null 2>&1) || { echo "BLOCKED: generation failed for: $P" >&2; exit 1; }
    H=$(awk '/^ids /{sub(/^ids /,""); print}' /tmp/hslm/gen_out.txt | md5 | cut -c1-16)
    lines="$lines$H  $(printf '%s' "$P" | cut -c1-48)"$'\n'
  done <<< "$PROMPTS"
  printf '%s' "$lines"
}

if [ "$MODE" = "--record" ]; then
  compute > "$GOLD" || exit 1
  echo "OK: recorded $(grep -c . "$GOLD") golden hashes -> $GOLD"
  cat "$GOLD"
  exit 0
fi

[ -f "$GOLD" ] || { echo "BLOCKED: $GOLD missing; run --record first" >&2; exit 1; }
NOW=$(compute) || exit 1
if [ "$NOW" = "$(cat "$GOLD")" ]; then
  echo "OK: $(grep -c . "$GOLD") greedy hashes match the golden file"
  exit 0
fi
echo "DRIFT: greedy outputs changed"
diff <(cat "$GOLD") <<<"$NOW"
exit 1