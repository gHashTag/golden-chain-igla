# HF upload disable — one-line uncommitted fix (2026-12-16)

## Why
`scripts/run_phase3.sh` hardcoded `HF_UPLOAD=1` (line 20), which overrode the `HF_UPLOAD=0`
env. So restarting the runner with `HF_UPLOAD=0` did NOT stop per-save uploads to the
PUBLIC repo `playra/hslm-t27-2m` (private:false). The owner asked to disable HF if no
permission; the repo is public (not private) and per-save wasn't clearly authorized →
disabled.

## Change (WORKING TREE — uncommitted, revertible)
- Line 20: `HF_UPLOAD=1` → `HF_UPLOAD=${HF_UPLOAD:-1}` (so env can disable).
- Killed the runner, relaunched with `HF_UPLOAD=0` (now honored).

## Verification
- 0 HF uploads after 01:29:2x (new runner, HF_UPLOAD=0). Last upload 01:28:49 (old runner, before kill).
- Trainer alive/fast: ~13900, 4.1951 s/step, ~425 tok/s. ws syncing (ckpt_13900, advancing; 14000+ next).
- Startup `reject ckpt_13100-13900: sha not in ws manifest` = stale ws manifest (files ARE present in ws; benign; forward sync continues). Offer to regenerate SHA256SUMS to clear if wanted.

## Status
- Uncommitted (not committed, not pushed). Revert: `git checkout -- scripts/run_phase3.sh`.
- Commit only with explicit GO.