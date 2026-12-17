#!/bin/bash
# hslm_cron supervisor — runs every 15 minutes (900 seconds)
# This replaces the launchd StartInterval mechanism since launchctl is
# blocked inside the Hermes gateway. The process survives session end
# via persist_on_release=true setting.
LOOP=1
while [ "$LOOP" -eq 1 ]; do
    /bin/bash /Users/playra/golden-chain-igla-task/scripts/hslm_cron.sh
    sleep 900
done
