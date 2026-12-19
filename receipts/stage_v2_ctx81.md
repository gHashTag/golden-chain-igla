# STAGE RECEIPT — HSLM v2 ctx-81 fine-tune (golden-chain-igla-task)

Updated 2026-12-19 04:55 +07. All numbers are command output, not estimates.
Branch: `v2/ctx81-kvcache` (PR #14451, issue #14450). v1 frozen: diff over v1
spec paths empty; `ckpt_28000.state` sha `465dc3c1…`, `ckpt_28000.bin`
`c7e630ff…`, `train.tok` `9631d315…`, `valid.tok` `d076d9e8…` = dossier values;
v1 eval binary reproduces `last_loss 3.0885 full_loss 2.9997` bit-exactly.

## The yardstick (owner 2026-12-19)

- Extrapolation without training is NEGATIVE (measured): v1 weights at ctx 81,
  243 windows: positions 0–26 bit-exact v1, positions 27+ degrade to ~6.2–6.5,
  `last_loss 6.3919 full_loss 5.0154` vs v1's 3.0885 at ctx 27.
- FAIR BASELINE: `b27_loss 3.1104` (b27_positions 4374, 81 windows) — v1 with
  its native sliding 27-token window scoring the SAME targets. v2 wins on the
  longer context iff its positions>=27 loss goes BELOW 3.1104. The same mode is
  the native-window regression guard on fine-tuned checkpoints.
- Smoke (150 steps, lr ~1e-6 schedule tail): valid_full_loss 5.0740 -> 4.8846 —
  recovery, not a win (owner's reading, confirmed by the baseline gap).

## Fine-tune stage (running)

- Config: `resume=28000 steps=31000 total=31000 seed=1729 eval_windows=243
  eval_every=250 ckpt_every=500 speed=2 lr_micro=100` (constant lr 1e-4,
  10x under the v1 peak 1e-3), artifacts in /tmp/hslm2/ (v2-only paths).
- Pre-declared stop rules (STAGE_RULES.txt): valid_full_loss > running_min +
  0.05 on two consecutive evals; NaN; disk < 10 GB; plateau review at
  < 0.01 / 1000 steps on the positions>=27 mean.

## Incident 2026-12-19 ~04:20 +07 (caught by the pre-declared eval curve)

- `lr_milli=100` was parsed as 100/1000 = 0.1 — 100x the v1 peak, not the
  intended 1e-4 (1e-4 is not expressible as an integer number of thousandths).
- Divergence at step 28250: `train_loss_last81 273.3385, valid_loss 283.3572,
  valid_full_loss 288.5868, gnorm 132.3560, lr 0.10000000`.
- Stop rule honored: stage killed at the first diverged eval (the rule required
  two; the second was spent nowhere — the reading was unambiguous).
- Damage: none. `ckpt_28000.state` re-hashed intact after the kill. The
  smoke's `ckpt_28050/28150` (lr ~1e-6 artifacts) remain in /tmp/hslm2.
- Fix: key renamed `lr_micro` (millionths: 1e-4 = 100, peak = 1000); commit
  `6247ae3aa`; stage relaunched from ckpt_28000 at 04:50 +07 (pid noted in the
  session log, screen session `hslmv2`, `caffeinate -s -i`).

## KV-cache quantization (simulated, accuracy only — measured)

- `kv_dtype` 0/1/2 on the same 243 windows, v1 weights: last_loss
  6.3919 / 6.3913 / 6.3772; full_loss 5.0154 / 5.0154 / 5.0508.
  int8 is free (±0.0000), int4 costs +0.035 full loss.
- Generation (30 tokens, seed 0): int8 = bit-identical ids to f64; int4
  diverges (EOS after 15 tokens).
- The cache is still f64 — NO memory saving; integer storage + per-channel K
  scales (KIVI) are the follow-ups. Named "simulated" in the specs.

## Toolchain pins

- t27c 0.5.2 (`target/release/t27c`, sha 59f49e42…), Zig 0.16.0
  (`~/t27-tools/zig-aarch64-macos-0.16.0/zig`, sha e6cd688d…, permanent path
  after the /tmp wipe took the old install).

## STAGE FINAL (2026-12-19 13:05 +07) — 31000/31000 done, rc 0

- valid_loss 3.1972, valid_full_loss 3.1672 (last81); wall ≈ 8.4 h at constant lr 1e-4.
- FAIR TEST on ckpt_31000 (243 windows, same targets as b27): mean pos 27–80 =
  **3.2290** vs b27_loss 3.1104 → **LOSE by +0.1186** (was +0.2102 at 30000,
  ~6.2–6.5 pre-fine-tune). Still falling: −0.0916 over the last 1000 steps;
  the linear crossing estimate (~1300 steps) is an upper bound of optimism —
  the decision goes by the CONTROL run, not the extrapolation (owner caveat).
- Native guard: mean pos 0–26 = 3.0436 — no regression vs the pre-fine-tune
  native slice (~3.05); the fine-tune did not hurt the v1 window.
- Control run (v1 model, ctx 27, same 3000 steps, same lr 1e-4, same data/
  seed): LIVE as train_hslm_c27 (spec fork with the lr_micro key only; v1
  frozen file untouched), log /tmp/hslm/control.log. When it lands, the
  aligned comparison = eval_v2 baseline27 mode against the control's final
  checkpoint (same targets, extra-training-only effect), plus bootstrap
  intervals over the 243 windows before any verdict.
- ckpt_31000 .state/.bin copied to ~/hslm-keep and Fornex:~/hslm-keep
  (Fornex: 12 cores, 62 GB RAM, Ubuntu 24.04, 270 GB free — viable transfer
  target; transfer AFTER the go/no-go, per systemd + permanent dirs, no secrets).

## Not done / open

- The stage curve vs `b27_loss 3.1104` — the go/no-go for the ~4.3-day full run.
- Real (integer) KV storage; ring buffer (needs pre-RoPE cache — own slice).
- w3070 GPU repair (blocker for any GPU training).
- HF Space Linux build check: blocked, Docker Spaces need PRO (402); bundle at
  `~/.hermes/cache/scratch/t27-linux-build-check-space`.
- Publishing v2 weights: held until the TinyStories/CDLA license question is
  resolved (same as v1).

## Addendum: 3.1104 base correction (2026-12-19)

- The  baseline cited in lines 14, 16-17, and 63-67 of this receipt was measured at step 28000 with 81 windows (), not at step 31000 with 243 windows.
- The correct 31000/243 baselines are: v2's own b27 = 3.1009 (confirmed identical between patched and unpatched binaries), and control (v1 ctx-27 at 31000) b27 = 3.0492.
- usage: tri status | stage | block | watch [sec] | health | tail [N] | flags should be set to 3.1009 (v2's fair short baseline) or 3.0492 (control baseline) for comparison, not 3.1104.
- Verdict NO-GO for four-day run at this budget (3000 steps, lr=1e-4) stands, with gap +0.1281 vs v2's b27 and +0.1798 vs control, both 95% CIs excluding 0.

## Addendum: 3.1104 base correction (2026-12-19)
- The `b27_loss 3.1104` baseline cited in lines 14, 16-17, and 63-67 of this receipt was measured at step 28000 with 81 windows (`eval_28000.txt`), not at step 31000 with 243 windows.
- The correct 31000/243 baselines are: v2's own b27 = 3.1009 (confirmed identical between patched and unpatched binaries), and control (v1 ctx-27 at 31000) b27 = 3.0492.
- `tri V2BASE` should be set to 3.1009 (v2's fair short baseline) or 3.0492 (control baseline) for comparison, not 3.1104.
- Verdict NO-GO for four-day run at this budget (3000 steps, lr=1e-4) stands, with gap +0.1281 vs v2's b27 and +0.1798 vs control, both 95% CIs excluding 0.
