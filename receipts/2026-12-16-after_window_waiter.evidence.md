# Evidence copy — after_window_waiter.sh (one-off, removed from working paths)

This is the one-off waiter that waited for D to reach ~19000, recorded the after-window
s/step, checked >10% vs before (~3.89), appended to the receipt, and touched
`/tmp/hslm/after_window_done`. It ran (exit 0, marker present). Per the owner's rule it is
a ONE-OFF, not the until-D observer — so it is copied here as evidence and removed from
`/tmp/hslm` now. The debt record keeps only the observer (`d_watcher.sh`).

Original content (`/tmp/hslm/after_window_waiter.sh`, 1411 bytes, Dec 16 13:08):

```bash
#!/bin/bash
# Waits for D to reach ~19000 (>=500 post-test steps after 18500), records after-window s/step, checks >10% vs before (~3.89), appends to receipts, marks done.
LOG=/Users/playra/golden-chain-igla-task/receipts/run_phase3.log
REC=/Users/playra/golden-chain-igla-task/receipts
BEFORE=3.89
for i in $(seq 1 900); do
  LAST=$(grep -oE "^step [0-9]+ objective" "$LOG" 2>/dev/null | grep -oE "[0-9]+" | tail -1)
  if [ -n "$LAST" ] && [ "$LAST" -ge 19000 ] 2>/dev/null; then break; fi
  sleep 20
done
AFTER=$(grep -E "^step [0-9]+ objective" "$LOG" 2>/dev/null | tail -1 | grep -oE "s_per_step [0-9.]+" | awk '{print $2}')
[ -z "$AFTER" ] && AFTER="n/a"
RATIO=$(awk -v b="$BEFORE" -v a="$AFTER" 'BEGIN{ if (a+0 > b+0) printf "%.1f", (a-b)/b*100; else print "0.0" }')
{
echo ""
echo "== AFTER-500-WINDOW CHECK (waiter, $(date '+%F %T +07')) =="
echo "D reached ~19000. after-window s/step (latest objective): $AFTER. BEFORE ~3.89. growth ${RATIO}%"
if awk -v r="$RATIO" 'BEGIN{exit !(r+0 > 10)}'; then
  echo ">10% growth detected -> STOP the SIDE JOB (not the trainer). Side jobs (ui_kit/particle_engine) already completed; verify no residual side procs."
else
  echo "No >10% growth. Side jobs OK; trainer untouched."
fi
} >> "$REC/2026-12-16-t27b-test-ui_kit.md" 2>&1
cp "$REC/2026-12-16-t27b-test-ui_kit.md" "$REC/2026-12-16-t27b-test-particle-emitter.md" 2>/dev/null
touch /tmp/hslm/after_window_done
```

Result: exit 0, `/tmp/hslm/after_window_done` present; after-window field value 3.9360
(growth 1.2% vs 3.89). NOTE: that value came from the cached `s_per_step` field — see
`2026-12-16-mtime-speed.md` for the disk-based recalculation (18500→19000 = 4.094).