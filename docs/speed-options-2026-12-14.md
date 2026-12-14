# Speedup options for subsequent IGLA-HSLM training — 2026-12-14

Scope: the HSLM Zig trainer (`build/train_hslm.zig`, 5363 lines, f64, CPU) used for the
8000→18000 line. All numbers below are quoted from the repo's own artifacts; nothing
was re-benchmarked while block B (10000→13000) was running.

## 1. What the machine actually measures (Mac M1 Pro, 8 cores, single core used)

| Run | tok/s | s/step | Source |
|---|---|---|---|
| pilot 8000→8010 (10 steps, cold) | 383.0 | 4.65 | `receipts/pilot_8000_8010.log:3` |
| reload 8010→8011 (1 step) | 175.6 | 10.15 (cold first step) | `receipts/reload_proof_8010_8011.log:3` |
| phase 2 8400→8511 | 225.9 | 7.89 | `receipts/run_phase2.log:7` |
| phase 3 8511→10000 (1489 steps) | 202.5 | 8.80 | `receipts/runner_v22.log:59` |
| observed band | — | 4.6–7.9 s/step | `receipts/2026-12-14-phase2-8011-8511.md:24` |
| full eval 19,683 windows (standalone) | — | 904 s (~15 min) | `receipts/fulleval_8511.log:4` |

Historical (VPS/Railway, different host — for contrast only): VPS pilot-3 3.36 s/step
(529 tok/s), pilot-4 3.49 s/step (511 tok/s), overnight 3.44 s/step — i.e. the VPS was
~1.7× faster than this Mac single-core. The acceptance matrix itself bans heavy runs on
this host (`t27/specs/tri/shootout/acceptance_matrix.t27:154`); the Mac runs are the
owner's explicit exception.

Trainer facts: all compute f64 (518 occurrences vs 22 f32), single core in the hot path,
partial threading only in auxiliary phases (`tr_par_run`), no GPU/BLAS/SIMD intrinsics.

## 2. Speedup options, with what was actually measured

All measured on the Railway lab (48 cores, load 47–90) — ratios are fair, absolutes not.

| Option | Speedup | Fidelity | Status |
|---|---|---|---|
| speed 3 — window KV reuse | 1.478× (323.5→478.1 tok/s) | bit-exact vs speed 2 | implemented, tests exist (`build/train_hslm.zig:4138-4162`), **never used by any run** |
| speed 4 — int8 matmuls | 2.02× vs s2, 1.30× vs s3 | approximate: logits <2%, k-loss <0.001, grads <5%; 300-step curves within 0.001 | implemented, error-bound tests (`:4172-4202`), **never used** |
| f32 compute | 1.15× (361 vs 314 tok/s) | max valid_full gap 0.0127 > 0.01 rule | **rejected** by its own pre-declared rule (`hslm_f32_study.t27:32-40`); negative control shows verdict is rule-driven |
| `threads=N` in cfg | untested (path exists: `tr_threads`, spawn/join `:5351-5353`) | digest-equality tests exist (`:4332-4353`) | never set in any run; **the checked-in binary looks stale** (missing `speed`/`profile`/`gradcheck` cfg strings vs the source) — rebuild first |
| GPU/MPS/Accelerate/fp16 | none attempted | — | no work exists; GPU backward is separate open issue (#10931–#10933) |

## 3. Recommendation for 13000→18000

1. Rebuild `train_hslm` from the current source into a **new binary** (do not swap under a
   running block; block B uses the old one).
2. Run the built-in self-tests (speed 1/2/3 bit-exactness, speed 4 bounds, thread digest
   equality) as the A/B harness — no retraining needed for correctness.
3. A/B on the Mac **after block B** (no contention): speed 3 vs speed 2, 10-step smoke with
   identical losses + 300-step curves with 13 evals, twice, same-moment start. s3 is
   bit-exact, so if the smoke matches, adopt it — free 1.48× with zero quality risk.
4. Only then consider s4 with a **pre-declared** accuracy gate (mirror the f32 study's rule:
   ADOPT iff max gap ≤ 0.01 nats AND speedup ≥ 1.10, plus a negative control that mutates
   one constant to prove the verdict is rule-driven). int8 changes the trajectory — treat
   as a line change, not a free speedup.
5. `threads=N`: test after s3; the digest-equality tests make it checkable. Expected gain
   depends on how much of the hot loop is parallelizable — unmeasured.
6. Skip f32 for this line (already rejected on accuracy); keep it in mind only if the line
   is ever restarted from scratch with a re-validation budget.
7. Eval speed: the 15–25 min full evals are ~10–15% of block time; check whether the eval
   path can use the thread pool before investing there.

Pre-declared verdict rules are the point: the f32 study rejected a 1.15× speedup on a
0.0127 gap. Copy that discipline for s4/threads.

## 4. Reusable benchmark methodology

- Speed-level lab protocol (`t27/specs/ml/train_hslm.t27:767-802`): same-moment starts,
  two repeats, 10-step smoke with identical losses, then 300-step curves with 13 evals;
  tok/s = windows×positions / train_s; caveat loaded host → ratios only.
- f32 study template (`hslm_f32_study.t27:20-44, 86-88, 204-206, 295-314`): interleaved
  runs, pre-declared ADOPT/REJECT rule, negative control.
- Profile marks (`profile=1/2`, 13 parts, `tr_profile_lines` `:2985-3010`) — documented but
  not evidenced in the captured logs; useful to find the real hot part before optimizing.
- Gate protocol unchanged: 19,683-window eval only for gates; 243-window evals are
  functional-only (`cfg/phase2-run-8011-8511.cfg:3-6`).

## 5. Unused resources / notes (no action taken)

- **Time Machine**: not configured anywhere in the tree (backup gap, not a speed item).
- **fornex / VPS**: `ckpt_18000` (pilot-4) is lost (VPS /tmp cleaned, fornex has no hslm
  artifacts). The VPS was the faster host (~1.7×); the policy puts heavy runs there. Moving
  13000→18000 to a VPS is an owner decision (access/keys/GO), not done here.
- **GPU line `igla-coder-gpu`**: explicitly a different line — do not touch
  (`MAP.md:64,95`); RunPod balance $108.18, no top-up.
- **Unused trainer cfg keys**: `synth`, `gradcheck` (useful as a correctness harness for
  experiments), `threads`, `profile=2` (only `profile=1` used).
- **Stale backups** (`t27/backups/`, `doctor-mvp-cleanup-backup/`): not ours to delete
  without GO (`MAP.md:118-124`).
- **Stale binary caveat**: `build/train_hslm` lacks cfg keys present in `train_hslm.zig`
  (possibly a speed-2-only build) — rebuild before any threaded/speed experiment.

## 6. Caveats

- No timing line yet for 10000→13000 (block B running at last scan) — do not cite it.
- 23.5-min eval estimate in the old receipt vs 904 s measured — host-load dependent.
- All speedup ratios come from a loaded 48-core lab; the Mac A/B in §3.3 is the only
  number that will matter for this line.
