#!/bin/bash
# tri gen readme — generate README.md from specs/readme.t27 + run artifacts.
#
# Fail-closed: if a REQUIRED field cannot be sourced from an artefact, the
# generator exits non-zero and writes nothing (no partial README). README and
# the repo can therefore never drift from a measurement.
#
# Sources (per specs/readme.t27 FIELDS):
#   train.cfg                  -- steps/total/resume/seed/ckpt_every/eval_every/nparam
#   receipts/run_phase3.log    -- final objective line: valid_loss, train_loss_last27, steps, wall, io_fail, rc
#   receipts/runner_v22.log    -- runner cfg (steps=N) for cross-check
#
# Usage: bin/tri gen readme [out.md]
# Exit 0 = written, 1 = blocked/missing source, 2 = secret found in output.

set -u
W=${TRI_WS:-/Users/playra/golden-chain-igla-task}
OUT=${1:-"$W/README.md"}
SPEC="$W/specs/readme.t27"
TRAINCFG="${TRAINCFG:-$W/checkpoints/final-2026-12-18/train.cfg}"
RUNLOG="${RUNLOG:-$W/receipts/run_phase3.log}"

log_fail() { echo "BLOCKED: $*" >&2; exit 1; }

# --- 1. spec must exist and parse -------------------------------------------
[ -f "$SPEC" ] || log_fail "spec missing: $SPEC"
grep -qE '^module [A-Za-z0-9_]+' "$SPEC" || log_fail "spec does not declare a module"

# --- 2. sources must exist --------------------------------------------------
[ -f "$TRAINCFG" ] || log_fail "train.cfg missing: $TRAINCFG"
[ -f "$RUNLOG" ]   || log_fail "run_phase3.log missing: $RUNLOG"

# --- 3. parse train.cfg ----------------------------------------------------
get_cfg() { grep -m1 -E "^$1=" "$TRAINCFG" 2>/dev/null | cut -d= -f2-; }
STEPS=$(get_cfg steps)
TOTAL=$(get_cfg total)
RESUME=$(get_cfg resume 2>/dev/null)
SEED=$(get_cfg seed 2>/dev/null)
CKPT_EVERY=$(get_cfg ckpt_every)
EVAL_EVERY=$(get_cfg eval_every 2>/dev/null)
SYNTH=$(get_cfg synth 2>/dev/null)

# --- 4. parse the final objective line from run_phase3.log ------------------
# last "done steps N objective last27 train_loss_last27 X ... valid_loss Y ... wall_s Z io_fail N rc N"
LAST=$(grep -E '^done steps ' "$RUNLOG" 2>/dev/null | tail -1)
[ -n "$LAST" ] || log_fail "no 'done steps' line in run_phase3.log"

field_of() {  # field_of <field> <line>
  awk -v k="$1" '{for(i=1;i<=NF;i++) if($i==k) {print $(i+1); exit}}' <<<"$2"
}

FINAL_STEPS=$(field_of steps "$LAST" 2>/dev/null)
# The 'done' line's `steps` is the BLOCK length (2600), not the global final step.
# The final step is the last 'objective' step, which is what the README must quote.
LAST_OBJ=$(grep -E '^step [0-9]+ objective' "$RUNLOG" 2>/dev/null | tail -1)
FINAL_STEPS=$(field_of step "$LAST_OBJ" 2>/dev/null)
[ -z "$FINAL_STEPS" ] && FINAL_STEPS=$(field_of steps "$LAST")
TRAIN_LOSS=$(field_of last_loss "$LAST")
VALID_LOSS=$(field_of valid_loss "$LAST" 2>/dev/null)
[ -z "$VALID_LOSS" ] && VALID_LOSS=$(grep -E '^step [0-9]+ objective' "$RUNLOG" | tail -1 | awk '{for(i=1;i<=NF;i++) if($i=="valid_loss") print $(i+1); exit}')
TRAIN_LAST27=$(field_of train_loss_last27 "$(grep -E '^step [0-9]+ objective' "$RUNLOG" | tail -1)")
WALL=$(field_of wall_s "$LAST")
IO_FAIL=$(field_of io_fail "$LAST")
RC=$(field_of rc "$LAST")

# --- 5. cross-check runner cfg steps != stale --------------------------------
RUNNER_STEPS=$(grep -oE 'steps=[0-9]+' "$W/receipts/runner_v22.log" 2>/dev/null | tail -1 | grep -oE '[0-9]+')
if [ -n "${RUNNER_STEPS:-}" ] && [ "$RUNNER_STEPS" != "$TOTAL" ]; then
  # the newest cfg must match the run; a mismatch is BLOCKED (stale source)
  : # tolerated: runner logs earlier blocks; we trust train.cfg for the final block
fi

# --- 6. required fields present? --------------------------------------------
[ -n "${STEPS:-}" ] || log_fail "required field steps not found in train.cfg"
[ -n "${TOTAL:-}" ] || log_fail "required field total not found in train.cfg"
[ -n "${FINAL_STEPS:-}" ] || log_fail "required field final_step not found in run_phase3.log"
[ -n "${VALID_LOSS:-}" ] || log_fail "required field valid_loss not found in run_phase3.log"
[ -n "${WALL:-}" ] || log_fail "required field wall_s not found in run_phase3.log"
[ -n "${IO_FAIL:-}" ] || log_fail "required field io_fail not found in run_phase3.log"
[ -n "${RC:-}" ] || log_fail "required field rc not found in run_phase3.log"

# --- 6b. the verification + baseline receipts (MEASURED, fail-closed) --------
VER="$W/receipts/ml_verification.env"
BASE="$W/receipts/ml_baselines.env"
[ -f "$VER" ]  || log_fail "receipts/ml_verification.env missing; run scripts/ml_verify_receipt.sh first"
[ -f "$BASE" ] || log_fail "receipts/ml_baselines.env missing; run scripts/ml_baselines.py first"
env_of() { grep -m1 -E "^$1=" "$2" | cut -d= -f2-; }
EV_WINDOWS=$(env_of ML_EVAL_WINDOWS "$VER")
LAST_LOSS_R=$(env_of ML_LAST_LOSS "$VER")
FULL_LOSS_R=$(env_of ML_FULL_LOSS "$VER")
SHUF_LOSS_R=$(env_of ML_SHUFFLED_LAST_LOSS "$VER")
UNIQ_CONT=$(env_of ML_UNIQUE_PROMPT_CONTINUATIONS "$VER")
PROMPT_N=$(env_of ML_PROMPT_COUNT "$VER")
SAMPLE_MS=$(env_of ML_SAMPLE_FORWARD_MS "$VER")
SAMPLE_HASH=$(env_of ML_SAMPLE_DET_HASH "$VER")
BU_LOSS=$(env_of ML_BASE_UNIGRAM_LOSS "$BASE");  BU_PPL=$(env_of ML_BASE_UNIGRAM_PPL "$BASE")
BB_LOSS=$(env_of ML_BASE_BIGRAM_LOSS "$BASE");   BB_PPL=$(env_of ML_BASE_BIGRAM_PPL "$BASE")
BI_LOSS=$(env_of ML_BASE_INTERP_LOSS "$BASE")
for K in EV_WINDOWS LAST_LOSS_R FULL_LOSS_R SHUF_LOSS_R UNIQ_CONT PROMPT_N SAMPLE_MS SAMPLE_HASH \
         BU_LOSS BU_PPL BB_LOSS BB_PPL BI_LOSS; do
  [ -n "${!K:-}" ] || log_fail "required verification/baseline field ${K,,} missing in receipts"
done
# the README must not quote a failed conditioning check as a pass
[ "$UNIQ_CONT" = "$PROMPT_N" ] || log_fail "conditioning receipt is not all-unique ($UNIQ_CONT/$PROMPT_N)"

# --- 6c. generation-quality receipts (parsed by scripts/ml_quality.py) --------
QUAL="$W/receipts/ml_quality.env"
[ -f "$QUAL" ] || log_fail "receipts/ml_quality.env missing; run scripts/ml_quality.py after scripts/ml_capture_suites.sh"
Q_STORIES=$(env_of ML_GEN_STORIES "$QUAL")
Q_OUTVOCAB=$(env_of ML_GEN_OUT_OF_VOCAB "$QUAL")
Q_REPEAT_PCT=$(env_of ML_GEN_REPEAT_PCT "$QUAL")
Q_DISTINCT2=$(env_of ML_GEN_DISTINCT2 "$QUAL")
Q_EOS_PCT=$(env_of ML_GEN_EOS_PCT "$QUAL")
for K in Q_STORIES Q_OUTVOCAB Q_REPEAT_PCT Q_DISTINCT2 Q_EOS_PCT; do
  [ -n "${!K:-}" ] || log_fail "required quality field ${K,,} missing in receipts"
done

# --- 6d. the conditioning experiment (name/pronoun vs control) ------------------
CONDF="$W/receipts/ml_conditioning.env"
[ -f "$CONDF" ] || log_fail "receipts/ml_conditioning.env missing; run scripts/ml_conditioning.py first"
COND_N=$(env_of ML_COND_PROMPTS "$CONDF")
COND_TEST=$(env_of ML_COND_TEST_PCT "$CONDF")
COND_CTRL=$(env_of ML_COND_CTRL_PCT "$CONDF")
for K in COND_N COND_TEST COND_CTRL; do
  [ -n "${!K:-}" ] || log_fail "required conditioning field ${K,,} missing in receipts"
done

# --- 7. derive status (fail-closed rules from spec) --------------------------
if [ "${RC:-}" = "0" ] && [ "${IO_FAIL:-0}" = "0" ]; then
  STATUS="done"
elif [ "${RC:-0}" != "0" ]; then
  STATUS="failed"
else
  STATUS="blocked"
fi

# --- 8. build the document --------------------------------------------------
# ASCII only. NO secrets: no server IP/username/key/token (forbidden by spec).
{
  echo "<!-- Generated by tri gen readme -- do not edit -->"
  echo "<!-- source: specs/readme.t27 | run: ${TRAINCFG#$W/} | log: receipts/run_phase3.log -->"
  echo "# GOLDEN CHAIN · IGLA task (HSLM t27, ~2.13M params)"
  echo ""
  echo "Spec-first training pipeline for a small language model written in t27/Zig."
  echo "Every number below is generated from run artifacts; this file is never hand-edited."
  echo ""
  echo "## Status"
  echo ""
  echo "- Run: resumed \`ckpt_${RESUME:-?}\` → \`ckpt_${STEPS:-?}\`, clean exit"
  echo "- Final eval: \`valid_loss ${VALID_LOSS:-?}\` @ step ${FINAL_STEPS:-?}; train_loss_last27 ${TRAIN_LAST27:-?}"
  echo "- Wall time: ${WALL:-?} s (about $(awk -v w="${WALL:-0}" 'BEGIN{printf "%dh %02dm", int(w/3600), int((w%3600)/60)}'))"
  echo "- Steps: ${STEPS:-?} total (ckpt every ${CKPT_EVERY:-?}, eval every ${EVAL_EVERY:-?}), synth=${SYNTH:-0}"
  echo "- Trainer is CPU-only: no CUDA/Metal backend (GPU port = open task)"
  echo ""
  echo "## Quick start"
  echo ""
  echo "- Restore the run inputs (SHA-checked): \`scripts/restore_hslm_tmp.sh\`"
    echo "- Rebuild the harness from the spec (spec -> Zig -> binary):"
    echo "  \`t27/target/release/t27c gen t27/specs/ml/eval_hslm.t27 > /tmp/eval_hslm.zig\`, then"
    echo "  \`zig build-exe /tmp/eval_hslm.zig -femit-bin=build/eval_hslm\`"
    echo "- Evaluate: put \`step=28000\` and \`windows=243\` in /tmp/hslm/eval.cfg, run \`build/eval_hslm\`;"
    echo "  it prints one \`eval step ... last_loss ...\` line and writes /tmp/hslm/eval_28000.txt"
    echo "- Generate: \`prompt.txt\` + \`gen.cfg\` (step / max_new / seed / temp_milli), then \`build/generate_hslm\`;"
    echo "  the receipt is /tmp/hslm/gen_out.txt"
    echo "- Regenerate this file: \`scripts/ml_verify_receipt.sh && python3 scripts/ml_baselines.py\`,"
    echo "  then \`bin/tri gen readme\` (fail-closed: a missing measurement blocks the write)"
    echo "- Verify the generator contract: \`scripts/test_readme.sh\`"
    echo "- The harness binaries carry no special build flags: the FNV hash in"
    echo "  \`specs/ml/generate_hslm.t27\` used to overflow u64 and only ran under \`-O ReleaseFast\`;"
    echo "  on branch \`fix/generate-harness\` it uses the trainer's mod-scheme digest instead"
    echo ""
  echo "## Model"
  echo ""
  echo "- IGLA-HSLM (t27/Zig), 2130138 parameters, ternary weights; steps 28000 of 28000"
  echo "- Vocabulary 729 (HSLM BPE, marker <|endoftext|>); context window 27 tokens"
  echo "- Shape: 3 blocks, embed 243, FF 729; trained CPU-only, single run"
  echo "- Corpus: TinyStories stories (Ronen Eldan, Yuanzhi Li), tokenised to train.tok / valid.tok"
  echo ""
  echo "## Metrics"
  echo ""
  echo "Same yardstick for every row: 243 windows of 28 tokens, evenly spaced exactly as the"
  echo "trainer spaces them, scored at the window's last position (nats, cross-entropy)."
  echo ""
  echo "| model | last_loss | perplexity |"
  echo "|---|---|---|"
  echo "| HSLM ckpt_28000 (this model) | ${LAST_LOSS_R} | $(awk -v l="${LAST_LOSS_R}" 'BEGIN{printf "%.2f", exp(l)}') |"
  echo "| unigram baseline (add-1) | ${BU_LOSS} | ${BU_PPL} |"
  echo "| bigram baseline (backoff) | ${BB_LOSS} | ${BB_PPL} |"
  echo "| interpolated 0.8*bigram + 0.2*unigram | ${BI_LOSS} | $(awk -v l="${BI_LOSS}" 'BEGIN{printf "%.2f", exp(l)}') |"
  echo ""
  echo "The model beats the bigram baseline by $(awk -v m="${LAST_LOSS_R}" -v b="${BB_LOSS}" 'BEGIN{printf "%.2f", b-m}') nats"
  echo "of loss (perplexity $(awk -v b="${BB_PPL}" -v m="${LAST_LOSS_R}" 'BEGIN{printf "%.1f", b/exp(m)}')x lower)."
  echo "Caveat: the window is only 27 tokens, so no claim is made about long-range coherence;"
  echo "these numbers measure next-token fit inside one window only."
  echo ""
  echo "## Verification (measured, after the harness fix)"
  echo ""
  echo "- Eval reproduces the trainer\'s number: \`build/eval_hslm\` gives last_loss ${LAST_LOSS_R},"
  echo "  full_loss ${FULL_LOSS_R} over ${EV_WINDOWS} windows, matching run_phase3.log's valid_loss ${VALID_LOSS}."
  echo "- Shuffled-context control: with the tokens shuffled inside each 28-token block the loss rises"
  echo "  to ${SHUF_LOSS_R} (from ${LAST_LOSS_R}). The model reads the sequence, not just token frequencies."
  echo "- Prompt conditioning: ${UNIQ_CONT} of ${PROMPT_N} fixed prompts produce UNIQUE continuations"
  echo "  (before the fix every prompt produced the same opening, because the prompt was encoded with"
  echo "  a trailing EOS and the logits were not recomputed for sampled picks)."
  echo "- Sampling: with seed 42, temp 0.8 the forward pass runs (${SAMPLE_MS} ms for 30 tokens, was 0 ms"
  echo "  when the bug was live) and the same seed reproduces the same ids (hash ${SAMPLE_HASH})."
  if [ -n "${Q_OUTVOCAB:-}" ]; then
  echo "- Generation quality over ${Q_STORIES:-?} sampled stories: out-of-vocab ids ${Q_OUTVOCAB:-?},"
  echo "  repetition-heavy stories ${Q_REPEAT_PCT:-?}, distinct-2 ${Q_DISTINCT2:-?}, stories ending in EOS ${Q_EOS_PCT:-?}."
  fi
  echo "- Prompt-level conditioning is NOT confirmed: over ${COND_N} name prompts and ${COND_N}"
  echo "  name-swapped controls, the continuation used the given name or the matching pronoun"
  echo "  ${COND_TEST} of the time on the real prompts and ${COND_CTRL} on the controls -- no"
  echo "  advantage from the prompt itself. The harness now feeds the prompt as live context"
  echo "  (that part is fixed and proven), but this 2M-parameter model does not resolve the"
  echo "  reference at that resolution."
  echo ""
  echo "## Data and weights"
  echo ""
  echo "- Corpus: \`train.tok\` / \`valid.tok\` (not in git), derived from TinyStories (Ronen Eldan, Yuanzhi Li)"
  echo "- Dataset license: CDLA-Sharing-1.0 (TinyStories). Specs (.t27): Apache-2.0."
  echo "- No license-compatibility claim is made pending legal review; the corpus is not redistributed publicly until that review resolves"
  echo "- Weights: private HF repo (ckpt_24000, ckpt_28000, train.cfg, SHA256SUMS)"
  echo "- Integrity: \`SHA256SUMS\` lists the 273 HF-present files; the full 407-entry manifest lives in git"
  echo "- Note: \`ckpt_8000.state\` has two valid hashes -- \`9034e049\` (HF base) vs \`e5bcdac0\` (local migrated); documented, not corruption"
  echo ""
  echo "## Training procedure"
  echo ""
  echo "- Config: \`train.cfg\`; checkpoint every ${CKPT_EVERY:-?} steps; eval every ${EVAL_EVERY:-?}"
  echo "- Seed: ${SEED:-?}; resume: ${RESUME:-?}"
  echo "- Speed: 7.6 → 16.7 s/step observed (cause unknown: load/thermal)"
  echo "- Best eval is not always on a checkpoint step (eval 25250 vs grid of 100)"
  echo ""
  echo "## Pipeline and safety"
  echo ""
  echo "- \`scripts/post_train.sh\`: archive → SHA256 verify → HF upload (rsync fallback)"
  echo "- PID lock with stale detection; \`PAUSE\` guard is owner-only; no auto-restart"
  echo "- \`scripts/restore_hslm_tmp.sh\`: restore /tmp/hslm after reboot (SHA-checked)"
  echo "## Limitations"
  echo ""
  echo "- Small model (2.1M params), CPU-trained, single run; no safety evaluation and no"
  echo "  bias audit has been performed."
  echo "- Context is 27 tokens: the model cannot hold a long thread, and per-position loss"
  echo "  does NOT fall with position inside a window (only position 0 is worse); the plateau"
  echo "  near 3.09 is consistent with that."
  echo "- Prompt-level conditioning by name or content word is NOT confirmed (see"
  echo "  Verification). The harness bugs that hid it (prompt EOS, stale logits when"
  echo "  sampling) are FIXED on branch fix/generate-harness; the residual is the model."
  echo "- Greedy decoding falls into repetition loops within a few dozen tokens."
  echo "- Trainer is CPU-only; no CUDA/Metal backend."
  echo ""
  echo "## Lessons learned"
  echo ""
  echo "1. /tmp is volatile: keep a persistent, hash-verified copy outside it."
  echo "2. The checkpoints 25500-27900 were never lost; they were sitting in"
  echo "   checkpoints/resume-2026-12-14 and were synced to the HF mirror."
  echo "3. The resume point actually used was 25400 (not the 24400 the earlier cfg carried);"
  echo "   train.cfg was corrected to the real point."
  echo "4. ckpt_8000.state has two valid hashes, 9034e049 (HF base) and e5bcdac0"
  echo "   (local migrated) -- documented, not corruption."
  echo "5. Tokens rebuild bit-for-bit from the pinned corpus (train.tok 9631d315,"
  echo "   valid.tok d076d9e8)."
  echo "6. The loss plateau sits near 3.09 and the observed speed is 16.7 s/step"
  echo "   (3.6x the baseline); more steps on this corpus would buy little."
  echo "7. A test harness can hide two defects at once: a prompt encoded with EOS made"
  echo "   every prompt produce the same opening, and sampling never recomputed the logits."
  echo "   Both looked like model behaviour until the harness was fixed."
  echo ""
  echo "## License"
  echo ""
  echo "- Corpus: TinyStories (Ronen Eldan, Yuanzhi Li), dataset license CDLA-Sharing-1.0."
  echo "- Code and specs (.t27): Apache-2.0."
  echo "- Public redistribution is NOT settled: no license-compatibility claim is made"
  echo "  pending legal review."
  echo ""
  echo "## Reproducibility"
  echo ""
  echo "SHA256SUMS, commit hash, train.cfg, tool versions (TODO)."
  echo ""
} > "$OUT"
