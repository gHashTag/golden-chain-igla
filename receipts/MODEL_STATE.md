# MODEL STATE — HSLM t27 (golden-chain-igla-task)

**Complete dossier. Do not lose. Updated 2026-12-18 22:35 +07 (second pass: harness fixed, full verification re-done).**
Source of truth: this file + `receipts/gen_greedy_28000.txt` + `receipts/run_phase3.log`.
Copy outside the repo: `/Users/playra/hslm-keep/`.

---

## 1. MODEL — summary

| Parameter | Value |
|---|---|
| Architecture | HSLM (ternary TWN), t27 |
| Size | 2,130,138 parameters |
| Vocab | 729 tokens (HSLM BPE) |
| Context | 27 tokens |
| Shape | 3 blocks, embed 243, FF 729 |
| Corpus | TinyStories (marker `<|endoftext|>`) |
| Final step | **28000 / 28000 — training COMPLETE** |
| Exit code | **rc 0**, io_fail 0 |
| train_last27 | 3.0204 (ppl 20.50) |
| valid_loss | **3.0885** (ppl 21.94) |
| valid_full_loss | 2.9997 (ppl 20.08) |
| Final eval (re-verified by binary) | `last_loss 3.0885 last_ppl 21.94 full_loss 2.9997 full_ppl 20.08` |
| train/valid gap | ~0.068 → no strong overfitting |
| Learning curve | plateau: gate 3.1128@24000 → 3.0885@28000 (only −0.024) |

**Status: model is trained and VERIFIED. Not "probably works" — proven three independent ways
(eval binary, baseline comparison, text generation with a fixed harness).**

---

## 2. WHY IT WORKS — THREE PROOFS

### 2.1 Eval binary (exact numbers)
```
# build (NOT t27c path — it does not write a file):
cd t27 && ./target/release/t27c gen ../t27/specs/ml/eval_hslm.t27 > /tmp/eval_hslm.zig
/tmp/zig-aarch64-macos-0.16.0/zig build-exe /tmp/eval_hslm.zig -femit-bin=build/eval_hslm

# run:
printf 'step=28000\nwindows=243\n' > /tmp/hslm/eval.cfg
build/eval_hslm
```
Results:
- step 24000 → `last_loss 3.1128 last_ppl 22.48 full_loss 3.0312 full_ppl 20.72` (bit-exact vs RECEIPT 2026-11-16)
- step 25400 → `last_loss 3.1554 last_ppl 23.46 full_loss 3.0231 full_ppl 20.55`
- step 28000 → `last_loss 3.0885 last_ppl 21.94 full_loss 2.9997 full_ppl 20.08` (matches the training log)

### 2.2 Baseline comparison (computed from the same valid.tok tokens)
Windows exactly as in `tr_valid_loss`: 243 windows, start = k*((N-28)//243), last position only.

| Model | last_loss (nats) | perplexity |
|---|---|---|
| **HSLM ckpt_28000** | **3.0885** | **21.94** |
| unigram baseline (add-1) | 5.8069 | 332.57 |
| bigram baseline (backoff) | 3.9057 | 49.69 |
| interpolated 0.8·bi + 0.2·uni | 4.0714 | 58.64 |

Source: `scripts/ml_baselines.py` → `receipts/ml_baselines.env` (same yardstick as the eval binary).
**NOTE: the first-pass numbers 3.5499 / 5.7085 / "1.6× better than bigram" are SUPERSEDED** — they
used a different smoothing. Honest current values: model beats bigram by 0.82 nats (2.3× lower
perplexity) and unigram by 2.72 nats (15× lower perplexity).

### 2.3 Text generation (greedy, seed=0, fixed harness)
Build (branch `fix/generate-harness`, no special flags):
```
cd t27 && ./target/release/t27c gen ../t27/specs/ml/generate_hslm.t27 > /tmp/generate_hslm_fixed.zig
/tmp/zig-aarch64-macos-0.16.0/zig build-exe /tmp/generate_hslm_fixed.zig -O ReleaseSafe \
    -femit-bin=/Users/playra/hslm-keep/generate_hslm_fixed
```
Run:
```
printf 'Once upon a time' > /tmp/hslm/prompt.txt
printf 'step=28000\nmax_new=40\nseed=0\ntemp_milli=800\n' > /tmp/hslm/gen.cfg
build/generate_hslm_fixed     # writes /tmp/hslm/gen_out.txt
```
Results: `receipts/gen_fixed_greedy_28000.txt` (8 prompts, 8 DIFFERENT continuations).

Observations:
- Before the fix all prompts produced the same opening; now 8/8 are unique (see section 11).
- The first ~25 tokens are fluent English conditioned on the prompt
  ("The farmer had three brown cows, so he decided to be careful and slide...").
- Greedy decoding then falls into repetition loops ("to play with its to play with its...") —
  typical for a 2M-param model without sampling; sampled stories show distinct-2 0.942.
- `params_hash_before == params_hash_after` → inference does NOT mutate weights. OK.
- Generation speed ~1.1–2.6 tok/s (single core, no GPU).

---

## 3. BUGS FOUND AND FIXED (t27 branch `fix/generate-harness`, owner GO 2026-12-18)

Three defects in `specs/ml/generate_hslm.t27`; all three are fixed in the branch, tests added,
binaries rebuilt in **ReleaseSafe with overflow checks** (no `-O ReleaseFast`).

### 3.1 Sampling path (seed≠0) never recomputed the logits
- `gen_next_token()` recomputed the logits via `hslm_forward(...)`.
- `gen_sample()` read `gen_logits` and never filled them.
- The generation loop called `gen_sample` when `cfg_seed != 0` → **no forward pass at all**.
- Evidence: sampled runs showed `gen_secs_ms 0`, `tok_per_s_milli 0`; output was mojibake.
- Fix: extracted `gen_recompute()`; the sampled branch calls it before `gen_sample`.
- Now: `gen_secs_ms 12274` for 30 tokens, output is readable English, same seed → same ids.

### 3.2 FNV hash overflowed u64
- `gen_params_hash`: `h = (h ^ (w & 255)) * 1099511628211` overflows u64.
- It only ran under `-O ReleaseFast`; safe builds panic on "integer overflow".
- Fix: the trainer's mod-scheme digest instead — `h = (h * 31 + (b % DIGEST_MOD)) % DIGEST_MOD`,
  same as `gen_digest`/`tr_digest` already in the spec. Runs in ReleaseSafe, no flag needed.
- The receipt hash changed from `01135ad7dd76bdf9` to `0000000094f4cba1` (expected: new scheme).

### 3.3 Prompt was encoded with a trailing EOS → prompt ignored
- `encode()` writes BOS + prompt tokens + EOS; EOS told the model a NEW document starts,
  so every prompt produced the same "Once upon a time..." opening.
- Fix: `gen_prompt_from_bytes()` encodes and strips the trailing EOS; the loop uses it.
- New spec test `the_prompt_keeps_live_context_without_eos` pins it.

---

## 4. TOKENS (rebuilt and accepted)

| file | sha256 | tokens | bytes | header |
|---|---|---|---|---|
| train.tok | `9631d31544f1733e752a7d7c92f67467fa5781cc4d917628d9641987521127d5` | 8557893 | 17115798 | HTOK v1 count u32LE |
| valid.tok | `d076d9e8fd8a4fd6ab1ee67d0d57cf770fb0597bdf0ccee87c69a21e0c284d91` | 7689354 | 15378720 | HTOK v1 count u32LE |

- Built by: `build/hslm_corpus` (from `t27/specs/ml/hslm_corpus.t27`), marker `<|endoftext|>` (13 bytes).
- Reads `/tmp/hslm/{train,valid}.txt` → `.tok.body` → `.tok`. Header: magic(4) + version u32=1(4) + count u32(4) + u16 LE tokens.
- Rebuild: `cp corpus/{train,valid_full}.txt /tmp/hslm/{train,valid}.txt && build/hslm_corpus`
  → **result is bit-identical to the reference**.
- `synth_train.tok`/`synth_valid.tok` do not exist and must not: the trainer creates them only at `synth=1`. Here `synth=0`.
- `build/token.json` → chmod 600 (contents never printed).

---

## 5. CHECKPOINTS

| step | .state sha256 | .bin sha256 | in manifest |
|---|---|---|---|
| 24000 | `0cae4cf8d1a5533162bd7f0b3886622bb3d6ddce8bdcd193dfc741ecec830467` | `256765e0fc830583926fa6d1c0de8098290af106fe7cd6a977bff889f4d5419b` | yes |
| 25400 | — | — | yes |
| 28000 | `465dc3c1d404900d1dafb4fe542f99bf4e8f10f616a863a559db47f754325209` | `c7e630ffa1637aacb463915a4ffd785f03199445dcafa460675b3a8fbd429481` | yes |

Manifest: `SHA256SUMS.txt` (407 lines). Local: `checkpoints/resume-2026-12-14/`.
**HF**: `playra/hslm-t27-2m` — 298 files, ckpt_28000 present; download + re-eval verified
(`scripts/ml_hf_repro.sh`: same sha, same eval line, same golden hashes).

> NOTE: `ckpt_24100..24400` are the "pre-fix" range, NOT in the manifest (trained before the
> newline/header fix). Do not use as a resume point without separate confirmation.

---

## 6. CONFIG

`/tmp/hslm/train.cfg` (copy: `/Users/playra/hslm-keep/train.cfg`):
```
steps=28000
total=28000
resume=25400        <- the ACTUAL point of the last run (24400 also appears in the journal)
seed=1729
eval_windows=243
eval_every=250
ckpt_every=100
profile=1
speed=2
synth=0
```
sha256 `7a4cc5902ed5eec008c0401f5897934aa441e4c419810564a96dbae8f94b48f4`

---

## 11. HARNESS FIX + FULL VERIFICATION (2026-12-18, second pass)

### 11.1 What changed in t27 branch `fix/generate-harness`
- `specs/ml/generate_hslm.t27`: prompt EOS stripped (`gen_prompt_from_bytes`), logits recomputed
  every step (`gen_recompute`), FNV hash replaced by the mod-scheme digest. New spec test added.
- `specs/ml/eval_hslm.t27`: new cfg key `pos=1` prints the per-position mean loss
  (`pos_loss` list at the end of the result line) — the position-wise view was not measurable before.
- Binaries: `/Users/playra/hslm-keep/generate_hslm_fixed`, `/Users/playra/hslm-keep/eval_hslm_pos`,
  both built **ReleaseSafe with overflow checks**. Spec tests: generate 8/8, eval 10/10.

### 11.2 Prompt conditioning (harness fixed, then measured)
- 8 fixed prompts, greedy: **8/8 unique continuations** (`receipts/gen_fixed_greedy_28000.txt`).
- 4-prompt gate inside `scripts/ml_verify_receipt.sh`: 4/4 unique, else the receipt build fails.
- Sampling (seed=42, temp 0.8): forward pass runs (5393 ms/30 tokens), same seed → same ids
  (hash `b026324c6904b2a9`), different seed → different text.

### 11.3 Context use (shuffle control)
| valid.tok variant | last_loss | perplexity |
|---|---|---|
| real | 3.0885 | 21.94 |
| shuffled inside each 28-token block | 8.6511 | ~2312 |
| globally shuffled | 9.0006 | ~8108 |

The model reads the SEQUENCE, not just token frequencies. Receipts:
`receipts/eval_28000_receipt.txt`, `receipts/eval_28000_shuffled_receipt.txt`.

### 11.4 Per-position loss (cfg `pos=1`)
`pos_loss 3.6609 2.9331 2.9185 ... 2.8965 3.0885` — position 0 is clearly worst (3.66), but
positions 1..26 show **NO monotone decline** (both halves average ~2.96). Within a 27-token
window the model does not get better with more context; that is an honest negative result.

### 11.5 Prompt-level conditioning by NAME — NOT CONFIRMED
`scripts/ml_conditioning.py` (50 name prompts + 50 name-swapped controls, greedy, 6 tokens):
- test prompts: continuation used the given name or matching pronoun **34%** of the time
- controls (name swapped, same template): **34%**
- No advantage from the prompt itself. Receipt: `receipts/ml_conditioning.env` (+`_rows.json`).
- Content-word test (10 words, 30 tokens): the word reappeared 0/10 times.
**The harness now feeds the prompt as live context (that part is proven); the model does not
resolve references at that resolution. This is the model's limit, not the harness's.**

### 11.6 Generation quality (60 sampled stories, temp 0.8, seeds 1..60)
`receipts/ml_quality.env` (parsed by `scripts/ml_quality.py` from
`receipts/gen_fixed_sampled.log`, captured by `scripts/ml_capture_suites.sh`):
- stories 60, generated ids 3923
- out-of-vocab ids: **0** (requirement met)
- repetition-heavy stories: **0%** (no 6-gram loop covering >40% of tokens)
- distinct-2: **0.942**
- stories ending in EOS: **33%** (the rest run to max_new; EOS handling works)

### 11.7 Regression golden (greedy)
- `receipts/ml_golden.txt`: 5 prompt → ids-hash pairs (prompt + continuation hashed, not prose).
- `scripts/ml_golden.sh` compares; run it before every commit that touches the generator,
  the harness or the checkpoint set. Wired into `scripts/test_readme.sh`.
- Current hashes: `3bf34d11d724544b`, `30a3d92d3ff04933`, `b2d8ec7622d26562`,
  `653f293f21480112`, `978fd41e3555d428`.

### 11.8 HF reproducibility (copy outside the Mac is usable)
`scripts/ml_hf_repro.sh`: downloads ckpt_28000 from the HF mirror, checks sha256 against the
local copy, then re-runs the eval and the golden greedy prompts with the HF copy in place.
Result: identical sha, identical eval line (3.0885), identical golden hashes. Receipt:
`receipts/eval_28000_from_hf.txt`.

### 11.9 README and its tests (all .t27)
- `specs/readme.t27` is the contract AND the test suite: sections, model shape, yardstick,
  token digests, legal field sources, required-field count, receipt key lists, quality rules,
  the shuffle rule, mandatory honesty strings, privacy patterns, status rules.
- `scripts/gen_readme.sh` (invoked by `bin/tri gen readme`) reads the measured receipts
  (`ml_verification.env`, `ml_baselines.env`, `ml_quality.env`, `ml_conditioning.env`) and is
  fail-closed: any missing measurement blocks the write. No `/Users/`, no keep-dir names,
  no `hf_` in the output (privacy scrub).
- `scripts/test_readme.sh` is a thin runner: `t27c parse` + `t27c gen` + `zig test` for the
  spec suite, plus the shell-level checks a spec test cannot do. **17 checks, 0 failures.**

---

## 7. WHERE EVERYTHING LIVES (survives /tmp)

| path | what |
|---|---|
| `/Users/playra/hslm-keep/train.tok` | reference train.tok (sha 9631d315…) |
| `/Users/playra/hslm-keep/valid.tok` | reference valid.tok (sha d076d9e8…) |
| `/Users/playra/hslm-keep/train.cfg` | config with resume=25400 |
| `/Users/playra/hslm-keep/SHA256SUMS.txt` | checkpoint manifest |
| `/Users/playra/hslm-keep/ckpt_24000.bin/.state` | gate checkpoint |
| `/Users/playra/hslm-keep/ckpt_28000.bin/.state` | final checkpoint (HF source) |
| `/Users/playra/hslm-keep/eval_24000.txt`, `eval_28000.txt` | eval outputs |
| `/Users/playra/hslm-keep/generate_hslm_fixed`, `eval_hslm_pos` | fixed binaries |
| `/Users/playra/hslm-keep/generate_hslm.t27.orig` | pre-fix spec, for the diff |
| `/Users/playra/golden-chain-igla-task/receipts/gen_fixed_greedy_28000.txt` | 8 unique generations |
| `/Users/playra/golden-chain-igla-task/receipts/gen_fixed_sampled.log` | 60 sampled stories |
| `/Users/playra/golden-chain-igla-task/receipts/gen_greedy_28000.txt` | first-pass generations |
| `/Users/playra/golden-chain-igla-task/receipts/eval_28000_receipt.txt` | eval, real valid.tok |
| `/Users/playra/golden-chain-igla-task/receipts/eval_28000_shuffled_receipt.txt` | shuffled control |
| `/Users/playra/golden-chain-igla-task/receipts/eval_28000_from_hf.txt` | eval from the HF copy |
| `/Users/playra/golden-chain-igla-task/receipts/ml_verification.env` | eval+shuffle+conditioning+sampling |
| `/Users/playra/golden-chain-igla-task/receipts/ml_baselines.env` | unigram/bigram baselines |
| `/Users/playra/golden-chain-igla-task/receipts/ml_quality.env` | generation quality |
| `/Users/playra/golden-chain-igla-task/receipts/ml_conditioning.env` | name-prompt conditioning |
| `/Users/playra/golden-chain-igla-task/receipts/ml_golden.txt` | regression golden hashes |
| `/Users/playra/golden-chain-igla-task/receipts/MODEL_STATE.md` | this dossier |
| `/Users/playra/golden-chain-igla-task/README.md` | generated model card |
| `/Users/playra/golden-chain-igla-task/scripts/ml_*.sh|py` | measurement scripts (all above re-runnable) |

---

## 8. WHAT IS NOT DONE / BLOCKERS

1. **w3070 CUDA probe — BLOCKED.** `nvidia-smi`: `librt.so.1: cannot read file data: Input/output
   error`. Broken WSL filesystem, not the GPU. Repair: disk space, SMART, journal, `wsl --shutdown`,
   raw VHDX copy, fsck. No training on w3070 before the repair.
2. **Sampling path broken** — FIXED (section 3.1, branch `fix/generate-harness`).
3. **HF-copy eval timeout** — DONE (`scripts/ml_hf_repro.sh`): same sha, same eval line, same hashes.
4. **Corpus license unresolved**: TinyStories + CDLA-Sharing-1.0 for redistribution.
   Publication hinges on this.
5. **Prompt-level conditioning NOT confirmed** (section 11.5) — the model's limit, not the harness.

---

## 9. WHAT IS FORBIDDEN (respected)

HF uploads (this session), commits and push, enabling cron (stays disabled), removing PAUSE
(owner-only), killing the trainer, editing specs/binaries without owner GO, new ad-hoc .sh,
heavy 19683-window evals on the Mac while E runs, copying corpus/tokens/checkpoints to w3070.

---

## 10. OWNER DECISIONS NEEDED

1. **GO to continue training** past 28000? (curve on plateau, 16.7 s/step, monitor=down)
2. **GO to relaunch E** (resume point 25400)?
3. **w3070**: repair the image — yes/no, and who.
4. **TinyStories/CDLA-Sharing-1.0** — may the model be distributed?
5. **Commit/push the branch** `t27:fix/generate-harness` + root-repo changes (README, specs,
   scripts, receipts)? Explicit GO required; nothing is committed yet.