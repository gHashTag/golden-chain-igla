# golden-chain-igla-task

HSLM training workspace for the **GOLDEN CHAIN × IGLA** closed loop:

```
spec (.t27) → t27c build/test → verdict → model update → new spec → …
```

with a signed receipt at every step. Full map, provenance and receipts: see
`GOLDEN_CHAIN_IGLA_MAP.md`.

## Model

**HSLM** — a very small ternary-transformer language model
(`NPARAM = 2,130,138` ≈ 2M). Trained end-to-end by a `t27` program compiled with
`t27c` on the **TinyStories** corpus. Trainer binary: `build/train_hslm`.
Run machine: Mac (Apple M1 Pro, 16 GB).

## Layout

| Path | What |
|---|---|
| `build/train_hslm` | trainer binary |
| `checkpoints/resume-2026-12-14/` | checkpoints, steps 8010–28000 (203 `.bin` + 204 `.state`) |
| `SHA256SUMS.txt` | fresh manifest, 407 files (matches `SHA256SUMS.txt.bak` for steps 8000–25400, 0 hash mismatches) |
| `state/tok/` | corpus: `train.tok` (~17 MB), `valid.tok` (~15 MB) — tokenized TinyStories |
| `state/train.cfg` | run config (`steps=28000`, `seed=1729`, `ckpt_every=100`) |
| `state/archive/pre-fix/` | archived `ckpt_24400` (pre-fix snapshot) |
| `state/post_train.done` | marker: post-training complete |
| `t27/` | submodule — the `t27` spec language + `t27c` |
| `GOLDEN_CHAIN_IGLA_MAP.md` | detailed map (provenance, checkpoints, receipts) |

## `state/` and corpus — conditions of use

`state/tok/train.tok` + `valid.tok` are the tokenized **TinyStories** corpus
(pinned provenance in the map: raw `train.txt` sha `11dd493e…`, `valid.txt`
sha `6874bae9…`; tokens `train.tok` sha `9631d315…`, `valid.tok` sha
`d076d9e8…`, reproduced bit-for-bit).

- **Without the corpus, training cannot be resumed.**
- The corpus is mirrored **only** to the **private** HF repo `playra/hslm-t27-2m`
  (the off-Mac durability copy). It is **not** for public redistribution.
- `state/` also holds `train.cfg`, `archive/pre-fix/ckpt_24400`, and the
  `post_train.done` marker.

## Off-Mac mirror (durability)

Private HF repo **`playra/hslm-t27-2m`** (Apache-2.0): checkpoints + `state/`
(with corpus) + manifest. Verify-back = LFS-hash comparison of all files via
`HfApi` (no download) + byte-compare of `28000`/`25400`/`24000` and the corpus.

## Lessons learned

- **`/tmp` is volatile — keep verified checkpoint copies outside it.**
  `ckpt_18000` (pilot-4) lived in `/tmp/hslm` on VPS `symbiotic-team2` (Fornex);
  when `/tmp/hslm` was cleaned it was **lost — unrecoverable** (verified
  2026-12-14; `GOLDEN_CHAIN_IGLA_MAP.md` line 89). Checkpoints in the persistent
  workspace (`checkpoints/`) and on HF survive reboots; `/tmp`-only copies do not.
  - Correction: an earlier worry that "steps 25500–27900 were lost" was **wrong** —
    they are present in `checkpoints/resume-2026-12-14/` (hash-verified). The only
    genuinely lost checkpoint is `ckpt_18000` from pilot-4 on the VPS.

## License

- HF repo `playra/hslm-t27-2m`: **Apache-2.0** (LICENSE file + README front-matter).
- This local repo: **no top-level LICENSE yet.** Add one matching HF (Apache-2.0)
  before any public push — owner decision.
- The corpus is **TinyStories**-derived (`roneneldan/TinyStories`); confirm that
  dataset's license is Apache-2.0-compatible before any public distribution.
