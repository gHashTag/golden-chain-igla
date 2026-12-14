# GOLDEN CHAIN × IGLA — Unified Map

**Date:** 2026-12-14 · **Machine:** Mac (Apple M1 Pro, 16 GB, 8 cores) · **Workspace:** `/Users/playra/golden-chain-igla-task/`
**Sources:** local repositories on the external disk `Mac-code-backup-playra-20261210`, GitHub (gh, account gHashTag), Hugging Face, receipt files 2026-11-16…11-19.

---

## 1. What GOLDEN CHAIN is (per epic t27 #8609, CLOSED)

GOLDEN CHAIN is a **closed loop** in t27:

```
spec (.t27) → t27c build/test → verdict → model update → new spec → …
```
with a signed receipt at every step (spec, compile result, test result, verdict, model update, timestamp, evidence link). Hand-written foreign code only shrinks (#8236).

**GOLDEN SERIES** (added 2026-10-31 in #8609) — the unifying narrative of t27:
- **GOLDEN TRIAD** (articles): 1. GoldenFloat (numbers, arXiv 2606.05017) → 2. Golden Ruler (verification, arXiv 2606.09686) → 3. **GOLDEN CHAIN** (execution/silicon, epic #8609).
- **GOLDEN OPERATING SYSTEM** (mechanisms, all in `t27/specs/golden/`): Golden Invariant (`golden_invariant.t27`, φ²+1/φ²=3 as a SHA-256 fingerprint), Golden Oracle (`golden_oracle.t27`, bit-for-bit referee), Golden Head (`golden_head.t27`), Golden Foundry (`golden_foundry.t27`, measured publication), Golden Spiral (`golden_spiral.t27`, 27-petal identity).

**Owner decision #13260 (OPEN, binding, 2026-11-07):** the Queen is extended, no second Queen; the golden chain is **section 7 of the existing `specs/queen/golden_chain.t27`** (no new file); a companion `specs/queen/golden_chain_runtime.t27` exists. The epic is 10 rings (ring 1 DeepSeek provider row … ring 10 agent guard).

---

## 2. GitHub: epics and issues on this topic

| Issue | State | What | Relation |
|---|---|---|---|
| [#8609](https://github.com/Trinity-S-AI-DNA/t27/issues/8609) | CLOSED | Epic GOLDEN CHAIN: anchors, contribution ledger, usage from receipts, many signers, a live atlas; GOLDEN SERIES | Root epic of the series; children #8603–#8607 |
| [#10024](https://github.com/Trinity-S-AI-DNA/t27/issues/10024) | CLOSED | Epic "our own model": IGLA CODER + HSLM in t27 + harness; 27-cell map `specs/igla/own_model.t27` (4 published / 23 verified / 0 gaps at close) | Checkpoint published: `playra/hslm-t27-2m` @ 39df9a77; tern-tc-9m/100m/500m also on HF |
| [#13260](https://github.com/Trinity-S-AI-DNA/t27/issues/13260) | OPEN | Epic queen: Queen over GODMODE, vertical stack, golden chain — 10 rings | golden chain = section 7 of `specs/queen/golden_chain.t27` |
| [#13999](https://github.com/Trinity-S-AI-DNA/t27/issues/13999) | CLOSED | Slice 1: restore the HSLM Zig trainer on master, continue from the published checkpoint, 4 metrics (tokens/s, s/step, steps/hour, memory) as receipts | FR-004: heavy runs on lab/VPS; local sessions orchestrate. Defect: resume resets timers → metrics 0.00 |
| [#14116](https://github.com/Trinity-S-AI-DNA/t27/issues/14116) | CLOSED | Slice 2 (IGLA CODER): generation entrypoint, frozen 30-task coding eval, measured verdict | Closed by PR #14117 (7bd8556cf, 2026-11-19): `generate_hslm.t27`, `state_digest_migration.t27`, `coding_eval/task_bank.t27` on master |
| [#10931](https://github.com/Trinity-S-AI-DNA/t27/issues/10931) | OPEN | Epic: HSLM backward on the GPU (#10932 PTX kernels, #10933 host glue) | Next infrastructure step for training |
| [#1037](https://github.com/Trinity-S-AI-DNA/t27/issues/1037) / [#1038](https://github.com/Trinity-S-AI-DNA/t27/issues/1038) | OPEN | [IGLA-Coder] P4 pretraining 50–200M / P5 multi-language eval harness | Old GPU line of igla-coder-gpu |
| [#14361](https://github.com/Trinity-S-AI-DNA/t27/issues/14361) | OPEN | igla: consent pipeline specs (default yes, opt-out, PII scrub, golden filter) | Privacy track (owner requirement before merge) |
| [#10183](https://github.com/Trinity-S-AI-DNA/t27/issues/10183) | OPEN | spec(ml): train_slice_model — a spec that trains for real and writes its checkpoint | Generalization of train_hslm |
| [#10858](https://github.com/Trinity-S-AI-DNA/t27/issues/10858) / [#10865](https://github.com/Trinity-S-AI-DNA/t27/issues/10865) | OPEN | t27b ledger: eval_hslm/ngram_hslm unlisted; re-save the ml_train_hslm.json seal | Seal bookkeeping for the ml specs |

---

## 3. Three training lines of "our" model

### Line A — HSLM (t27, trainer generated from specs; the primary line)

Model: decoder-only transformer, ctx 27, vocab 729, embed 243, ff 729, 3 blocks × 3 heads of 81; TWN ternary matrices with f64 shadows; NPARAM = 2,130,138 (30 segments); LAMB (lr 1e-3, warmup 2000, cosine → 1e-6), global L2 clip 1.0. The `.state` checkpoint = 64-byte header (magic `T27S`, FNV digest at byte 52) + 3·NPARAM f64.

**Chronology (receipts `t27/artifacts/golden-chain/2026-11-16-resume/`):**

| Stage | Date | What | Result |
|---|---|---|---|
| Publication | 2026-10-19 | ckpt_8000 (TinyStories, 8,000 steps, Railway lab) on HF | valid ppl 25.26 (eval_8000_w19683: 19,683 windows); beats bigram, loses to trigram |
| CPU_RESUME_V1 | 2026-11-16 | resume 8000→8010 on Mac (zig 0.16.0, worktree dsh-8087977d) | RC30 root-caused and bypassed (digest=0 + steps=ABSOLUTE); baseline matched bit-for-bit; EXECUTION PASS, metrics 0.00 (timer defect) |
| Overnight | 2026-11-17 | generation entrypoint + frozen bank v1 (30 .t27 tasks) + code corpus (3,279 specs, 15,074,712 train / 2,121,285 valid tokens) | TinyStories generation coherent, deterministic Mac↔VPS (criterion A ✓) |
| pilot-2 | 2026-11-17 | +500 steps on the full spec corpus (VPS) | code valid ppl 2055→12.27; greedy whitespace collapse; parse 30/30 is a checker-only artifact |
| pilot-3 | 2026-11-17 | +2,000 steps on the fn corpus | ppl 9.57; 5/30 parse |
| **pilot-4 (where it stopped)** | 2026-11-17/18 | +8,000 steps (10,000 cumulative code-adaptation) → **ckpt_18000**, `.state` sha `81cdeb5a95f80c0b…` (VPS /tmp/hslm) | code valid ppl **7.92**; collapse gone but 22/30 tails imitative, **pass@1 0/30** |
| V10 | 2026-11-18 | Cross-model reference on the same bank | Qwen2.5-Coder-0.5B **23/30**, DeepSeek-Coder-1.3B 0/30 (Rust idiom), IGLA 0/30 → conclusion: **not only capacity — the 27 window / 729 vocab cannot even see the .t27 grammar** |

**Verdict on the goal (V8):** EXECUTION PASS (the train/save/reload/generate/measure loop runs end to end), QUALITY: the ≥5 pass@1 threshold not reached, threshold not lowered, the goal continues.

**Next steps queued at the stop** (from #13999 FR-003, each its own issue): fast eval loop, LoRA + replay, corpus, router, IGLA CODER fine-tune; architecturally — a wider window/vocab (V10 finding).

### Line B — IGLA CODER (repo `igla-coder-gpu`, GPU/RunPod, Python→C)

GPU pilot of the code model (September 2026): RUNPOD_PILOT_FINAL_REPORT, IGLA_PILOT_FINAL_REPORT, LEDGER, HANDOFF. Bottom line: **the 9M wall = SEMANTIC REACH** (not capacity), the repair_body lever (+1/30 at budget 15), the paired A/B protocol (`SC_SEED`); `native_resume/` moves the hot loop to C (engine_forward.c, engine_objective.c, RESUME-RECEIPT). t27 link: `specs/igla/coder/*` (arch, bench_proxy, benchmark, dataset, eval) + `ncoder_igla-coder-*` seals; the PTX backend (#10360, int8 mma.sync) is open work under #14137 (T27_NATIVE_NVIDIA_MVP).

### Line C — IGLA RACE (repo `trios`, Rust)

The canonical pipeline `trios-trainer-igla` → locally `trios/crates/`:
- **trios-trainer** — "IGLA Training Single Source of Truth" (README: cargo run -p trios-trainer --bin trios-train -- --config configs/champion.toml --seed 43); FineWeb-Edu 10B results: 196K parameters, hidden=384, AdamW lr 0.003.
- **trios-igla-race / -race-hack / -race-pipeline / trios-igla-trainer / trios-train-cpu** — fleet/rollout: runbook TASK-8 (multi-machine rollout, NEON postgres, MACHINE_ID, 4–8 workers per machine), `crates/trios-igla-race/schema/igla_race.sql`.
- Local results: `.trinity/results/igla_train_seed42/43/44.json` (bigram-embedding, dim 64: bpb 7.0 → 3.9–4.1, 88–139 s per run) and `igla_stack_502.md`, `three-roads-igla-race-shrink.json`.
- Operations: `.trinity/docs/igla-race-operator-runbook.md`, skill `.trinity/skills/trainer-igla-sot`.
- IGLA RACE v2 replaces BENCH-001 (docs/proposals/DARPA_CLARA_PROPOSAL.md in trinity).

**How the lines relate:** A — the language model as t27 specs (ternary, 2M); B — the IGLA CODER code model (GPU, up to 9M+); C — the RACE competitive harness around trainers. Epic #10024 is the shared umbrella (IGLA CODER + HSLM + harness).

---

## 4. Where everything physically lives

| What | Path | State |
|---|---|---|
| t27 (canonical) | disk `…/t27` (branch docs/ecsm-core-agents, dea621f09 2026-12-10, dirty 68 — mostly the UI-Kit track #14158) | slice-2 (#14117) in history ✓ |
| t27 (clean build clone) | `~/golden-chain-igla-task/t27` (master ac6e2574) | clean ✓ |
| Receipts 2026-11-16…18 | `t27/artifacts/golden-chain/2026-11-16-resume/` (V1…V10, RECEIPT, FROZEN_MANIFEST, SHA256SUMS) | copied to workspace/artifacts/ |
| Base checkpoint | HF `playra/hslm-t27-2m`: ckpt_8000.bin (4,971,796 B), ckpt_8000.state (51,123,376 B, sha `9034e049…`) | downloaded → `workspace/checkpoints/hslm-t27-2m/` |
| Code-adaptation checkpoint | ckpt_18000 (pilot-4), was on VPS /tmp/hslm, sha prefix `81cdeb5a95f80c0b` | **LOST — unrecoverable** (checked 2026-12-14 via the t27-agent-onboarding v2 key: VPS fornex `symbiotic-team2.symbioticeda.com` answers, but /tmp/hslm is cleaned and ~/t27 there holds no hslm artifacts) |
| TinyStories corpus (pinned) | train.txt 24,999,431 B sha `11dd493e…`; valid.txt 22,502,601 B sha `6874bae9…`; tokens train.tok `9631d315…`, valid.tok `d076d9e8…` | **reproduced bit-for-bit** in `/tmp/hslm/` (see §5) |
| Code corpus (.t27 specs) | 3,279 files → 15,074,712 tokens, concat sha `4b286186…` | rebuilt from the clone when needed |
| trios | disk `…/trios` (feat/rings-src, 3035ad7bf3 2026-11-16, dirty=4 untracked) | RACE crates in place |
| igla-coder-gpu | disk `…/igla-coder-gpu` (feat/int8-mm-optin, dirty 142 — mostly results/, r4_fresh_process/) | untouched |
| golden-chain-international | disk `…/golden-chain-international` (Green/White Paper v0.9, issue #140) | source of epic #8609 |
| GPU-line weights (igla-coder-gpu, PyTorch — **a different line, do NOT touch**) | `ckpt_predecay.pt` ×8: 53,979,605 B ×4 (data_shakedown/data_v03real/data_v03slab/data_v03tasks), sha `ab506713…/774a94ea…/4cf7085b…/7d603d8c…`; 152,343,629 B ×3 (out25m, out25m_b, out25m_c), sha `f235c263…/fe1ea672…/4d58b54b…`; 152,347,789 B (work/pilot_gpu), sha `05cc6bf5…` | inventoried 2026-12-14 (full sha256 in `workspace/artifacts/igla-coder-gpu/PT_WEIGHTS_INVENTORY.txt`); deletion requires owner GO |
| trinity | `…/trinity` — ⚠️ NAME COLLISION: `.trinity/ralph/golden_chain/` (February, a 9-link TRI DECOMPOSE→…→DECISION cycle) and a dozen `deploy/trinity-nexus/docs/research/trinity-golden-chain-v*.md` — a **different** "golden chain" (blockchain research), NOT the t27 GOLDEN CHAIN | flagged as a name duplicate, not logic |

---

## 5. Restoring training on this Mac (2026-12-14, facts)

| Step | Status | Evidence |
|---|---|---|
| Rust toolchain (for t27c) | ✓ cargo 1.100.1 / rustc 1.100.1 | rustup stable aarch64 |
| Zig 0.16.0 (for the generated trainer) | ✓ | `~/tools/zig-0.16.0/zig version` → 0.16.0 |
| t27c (the compiler) | ✓ release, 10.8 MB | `cargo build --release -p t27c`, 1m19s |
| Corpus | ✓ bit-for-bit | hslm_corpus.t27 → zig → 6.6 s; train.tok `9631d315…` ✓, valid.tok `d076d9e8…` ✓ |
| Checkpoint migration (RC30 digest=0) | ✓ triple match | digest **539461042** ✓, stored=0 ✓, migrated-file sha **e5bcdac0…** ✓ = RECEIPT |
| /tmp/hslm/ files | ✓ | train.tok, valid.tok, train.cfg (steps=8010, total=8010, resume=8000, seed=1729, eval_windows=19683), ckpt_8000.state |
| train_hslm.t27 → zig → binary | ✓ | `build/train_hslm` (ReleaseFast) |
| Pilot resume 8000→8010 | (this session) | see `workspace/receipts/2026-12-14-mac-resume.md` |
| Continuation with metrics | (this session) | see the same receipt |

**Constraint (FR-004 #13999):** heavy runs belong on the lab/VPS; local sessions orchestrate. Continuing on the Mac is the owner's explicit decision (a 2M model — acceptable); the base checkpoint is not overwritten (migrated copy + new checkpoints under a new label).

---

## 6. Duplicates (analysis; deletion only as separate commits after GO)

1. **"golden chain" name collision**: `trinity/.trinity/ralph/golden_chain/` + `trinity/deploy/trinity-nexus/docs/research/trinity-golden-chain-v*.md` — blockchain research, unrelated to the t27 GOLDEN CHAIN. Keep everything; add a disclaimer in t27 docs. Do NOT delete without triage — a different track.
2. **t27 worktrees**: 13 "prunable" registrations (dsh-*, golden-lane, pareto-*, .lane/*) — stale `.git/worktrees` entries; `git worktree prune` is safe (touches no files).
3. **trios trainers** (LOC: trios-trainer 4,132 = SSOT; trios-igla-race 10,577; race-pipeline 3,935; train-cpu 2,722; igla-trainer 442; race-hack 321): the RACE crates are required by the runbook; trios-train-cpu and trios-igla-trainer are consolidation candidates after a call-graph check (note: seals reference trios_train_cpu ports). Separate decision.
4. **Code corpus**: two recipes exist (V5 3,279 files / the older full-spec corpus of pilot-2) — when resuming code adaptation, use the fn corpus of pilot-3/4 (V8) and keep ONE generator.
5. **igla-coder-gpu dirty 142**: uncommitted results/ and r4_fresh_process/ — not duplicated logic but unsaved runs; they need backup into results, not deletion.

---

## 7. Appendix: receipts of this session

- `workspace/artifacts/` — 76 files from the disk (receipts 2026-11-16…18, runbook, RACE JSON results, HANDOFFs, spec snapshot) + SHA256SUMS.txt
- `workspace/checkpoints/hslm-t27-2m/` — ckpt_8000.bin/state + eval + model_card + run.log (shas verified)
- `workspace/corpus/` — train.txt/valid.txt (pinned shas) and the raw downloads
- `workspace/receipts/2026-12-14-mac-resume.md` — acceptance of the resume pilot and the continuation with metrics
- `workspace/build/` — hslm_corpus(.zig/bin), train_hslm(.zig/bin)
