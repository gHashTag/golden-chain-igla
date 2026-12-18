# Block D launch (18000 -> 23000) — receipt, 2026-12-16 ~12:33 +07

Owner GO: "GO D: 18000 -> 23000" + 6 confirmations (see owner message). Proactive + safe.

## Done (verified)
- Protected copy 18000 -> /Users/playra/hslm-18000-backup-20261216 (read-only, sha256):
  state 58888374b3119b1129858853508cb9b2154a07e23da7867a6e5cc722cbc68d0e
  bin   84a83025ecbba4113c5853f2f8dabecd8964cd3035dbcbeabd8eccdea0355665
  ws == tmp == backup == /tmp/hslm/gate18000 (all four match).
- HF_UPLOAD default 0 committed LOCAL (no push): commit dd51692 "HF_UPLOAD default 0 (opt-in uploads) per owner GO".
- Old /tmp/hslm/PAUSE (15th) removed AFTER verifying the D launcher (run_phase3.sh) does NOT read it:
  run_phase3.sh PAUSE refs = 0 (hslm_cron.sh references it but is not the D launcher and cron proc is not running).
- Block D RUNNING: runner pid 23190 (session proc_d7f71beb2e37, persist_on_release, notify), trainer train_hslm_v2.
  runner log: "block: verified resume 18000 -> 23000", "cfg ... steps=23000 ... speed=3", "trainer launched".
  TLOG: from_step 18000 -> 23000, v2/speed3. HF_UPLOAD=0 (off), no external milestone (23000 not in MILES 10000/13000/18000).
  No second instance (pgrep clean before launch).

## Blocked / not done (honest)
- HF repo playra/hslm-t27-2m NOT made private: PATCH returns 404 "Cannot PATCH /api/models/playra/hslm-t27-2m"
  (GET 200, token valid). Repo still public (private=false). Uploads remain OFF (HF_UPLOAD=0). Publish 18000
  still needs separate GO AND private first; privacy change needs the HF UI or a method this endpoint supports.

## Gate 18000 — staged, launch PENDING 500-step baseline (owner item 3)
- Gate eval on a COPY (/tmp/hslm/gate18000, sha == ws 18000), cfg steps/total/resume=18000 eval_windows=19683,
  old binary build/train_hslm (s2, bit-exact vs s3), nice 19, 1 core (taskset -c 0), eval-only, log
  receipts/gate-18000-parallel.log. NOT launched yet: D just resumed step 18000 (0 training steps), so the
  500-step s/step baseline (item 3) is not available (~12 min at speed 3). Plan: measure 500-rolling s/step
  BEFORE launching the gate eval; launch gate on copy (nice 19, 1 core); monitor s/step; STOP the SIDE JOB
  (never the trainer) if 500-rolling grows > +10%; after gate, measure again. Gate receipt 3.1221 (PASS vs
  3.2402) already exists from 15th cron; this parallel run re-confirms on the copy.
- Rollback path if D/gate fails: protected copy (read-only) + ws ckpt_18000 -> rollback to 18000.

## .t27 port
- port/automation/automation.t27 written (state machine: lock single-owner, STALL by missing ckpt >3x median +
  CPU<20% two samples, LADDER not PAUSE, auto-pause only with no live trainer, verified ckpts size+sha,
  side eval stop >+10% 500-rolling, other load 3%, memory guard kills side job not trainer, gate rollback to
  18000, DRY_RUN no side effects) with tests + invariants. Syntax matches existing .t27 specs. Typecheck pass advisable.

## Threshold (owner clarification)
- side eval (parallel gate): STOP side job if 500-rolling s/step grows > +10%.
- other load (builds/port): 3% remains the rule.
- Unified threshold not chosen (split kept). Owner: state explicitly if a single threshold is wanted.

## Next steps (pending)
1) after D reaches 500 steps (~12 min): measure 500-rolling s/step baseline, then launch gate-18000 on copy
   (nice 19, 1 core) with the s/step guard (STOP gate eval, not trainer, if >+10%); after gate, measure again;
   write gate receipt.
2) HF private: needs UI/write method (API PATCH 404 here) before any 18000 publish (separate GO).
3) typecheck port/automation/automation.t27.
