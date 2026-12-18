# Review findings (read-only traversal) — 2026-12-16

Collected from the attached review + local read-only traversal. **Not injected into GOLDEN CHAIN until D ends.**

## Traversal (read-only, nice 19; local git only — no GitHub connector)
- `t27`: `git fetch --all`, `git branch -r`, `git grep` (read-only, nice 19).
  - No `fix/509-qat-v2` branch; no atomic-sha256-reread save pattern in `.t27`/`.zig` — **expected**, it lives in `trios-trainer-igla`, not t27.
- `good-time-agency`: `git branch -r` — no relevant branches (fix/509-qat-v2 etc.).
- `trios-trainer-igla`: **NOT present on disk** (maxdepth-6 find returned nothing). So the traversal could not cover it directly; cloning would be a write (not read-only), a separate decision.
- (Public pages were reviewed, not the repos/branches — no GitHub connector; full traversal is local git only.)

## Findings to collect
1. **IGLA RACE BPB retracted** (trios-trainer-igla): `checkpoint::save` was a stub and wrote nothing → nothing reproducible. Conclusions like "AdamW better than Muon" (2,217 vs 2,411) rest on the retracted numbers — **not evidence**.
2. **`fix/509-qat-v2`** (trios-trainer-igla, not merged): atomic checkpoint save with `sha256` by bytes re-read from disk, plus provenance and uncertainty budget. Cross-check our verification (checkpoint written and read byte-for-byte).
3. **Planned but unmeasured** (roadmap only, no valid results): muP lr transfer, schedule-free/WSD vs cosine, EMA, JEPA/NCA — **hypotheses, not proof**.
4. **Reference config #10372 (HSLM):** ctx 27, batch 66, lr 1e-3, warmup 2000, cosine, clip 1.0, weight decay 0.01, fixed seed; optimizer LAMB (beta 0.9/0.999, eps 1e-6, trust ratio limit 10). Compare with D's actual config, **record divergences, don't change the running run**.
5. **IGLA CODER:** small code-gen model trained on the IGLA RACE stack, connected to t27. Slice 2 (PR #14117): trainer resume fixes, state-digest migration, frozen eval of 30 code tasks, #14083 audit. Read frozen eval + resume fixes first.
6. **Chain rules #13999:** everything new in `.t27`, no shell on the critical path, heavy runs on lab/VPS, fast eval/LoRA/corpus/router/IGLA CODER fine-tuning as separate slices.

## Implementation (per the review)
- Each idea as a hypothesis: one variable, pre-registered criterion, multiple seeds, full eval on same windows, receipt. Golden Zig trainer and running D unchanged.

## #13999 constraints
- An observer on script / heavy things on w3070 contradict the rules **if on the critical path**.
- w3070 itself isn't forbidden; suitable as a **non-critical** machine.

## Unverified / pending
- `fix/509-qat-v2` and the `checkpoint::save` stub not verified — trios-trainer-igla not on disk.
- D's actual config vs #10372 reference not yet compared (record divergences, no change to the run).