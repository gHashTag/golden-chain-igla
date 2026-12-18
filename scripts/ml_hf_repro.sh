#!/bin/bash
# ml_hf_repro.sh -- the copy outside the Mac is not just hash-equal, it is USABLE.
# Downloads ckpt_28000 from the HF mirror into a scratch dir, checks the sha256
# against the local copy, then runs the eval and the golden greedy prompts with
# the HF copy in place. Pass = same eval line, same golden hashes.
#
# Usage: scripts/ml_hf_repro.sh
set -u
W=${TRI_WS:-/Users/playra/golden-chain-igla-task}
K=/Users/playra/hslm-keep
HF=$(mktemp -d)
trap 'rm -rf "$HF"' EXIT

echo "== 1. download from the HF mirror =="
hf download playra/hslm-t27-2m ckpt_28000.bin ckpt_28000.state \
  --local-dir "$HF" > "$HF/dl.log" 2>&1 || { echo "BLOCKED: hf download failed"; tail -5 "$HF/dl.log"; exit 1; }

echo "== 2. sha256: HF copy vs local copy =="
for F in ckpt_28000.bin ckpt_28000.state; do
  A=$(shasum -a 256 "$HF/$F" | cut -c1-64)
  B=$(shasum -a 256 "$K/$F" | cut -c1-64)
  if [ "$A" = "$B" ]; then echo "  PASS: $F $A"; else echo "  FAIL: $F differs ($A vs $B)"; exit 1; fi
done

echo "== 3. eval with the HF copy in place =="
cp /tmp/hslm/ckpt_28000.bin "$HF/local.bin" 2>/dev/null
cp /tmp/hslm/ckpt_28000.state "$HF/local.state" 2>/dev/null
cp "$HF/ckpt_28000.bin" /tmp/hslm/ckpt_28000.bin
cp "$HF/ckpt_28000.state" /tmp/hslm/ckpt_28000.state
cp "$K/valid.tok" /tmp/hslm/valid.tok
printf 'step=28000\nwindows=243\n' > /tmp/hslm/eval.cfg
LINE=$(cd "$W" && "$K/eval_hslm_pos" 2>/dev/null)
echo "  eval: $LINE"
echo "$LINE" > "$W/receipts/eval_28000_from_hf.txt"
echo "$LINE" | grep -q 'last_loss 3.0885' || { echo "  FAIL: HF copy gives a different loss"; exit 1; }

echo "== 4. golden greedy prompts with the HF copy =="
GEN_BIN="$K/generate_hslm_fixed" bash "$W/scripts/ml_golden.sh" || { echo "  FAIL: golden drift with the HF copy"; exit 1; }

# restore the local copies
cp "$HF/local.bin" /tmp/hslm/ckpt_28000.bin 2>/dev/null
cp "$HF/local.state" /tmp/hslm/ckpt_28000.state 2>/dev/null
echo "OK: the HF copy reproduces the eval line and the golden hashes"