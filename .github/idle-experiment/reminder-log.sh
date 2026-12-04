#!/bin/bash
#
# The simulator's system log from the notification daemon and SpringBoard,
# over the last few minutes, kept whole, and its lines about the game printed.
#
#   reminder-log.sh UDID LABEL [MINUTES]
#
# Run right after a pass that ends with `ReminderEndToEnd`, so the window
# holds that test: whether the reminder was delivered, and whether a banner
# was shown or held back, in iOS's own words. Writes
# $RUNNER_TEMP/LABEL-system.log. Throwaway, for #160's experiment.
set -uo pipefail

UDID=$1
LABEL=$2
MINUTES=${3:-6}
OUT="${RUNNER_TEMP:-/tmp}/$LABEL-system.log"
xcrun simctl spawn "$UDID" log show --last "${MINUTES}m" --style compact --info --debug \
  --predicate 'process == "usernotificationsd" OR process == "SpringBoard"' > "$OUT" 2>&1
echo "$LABEL: $(wc -l < "$OUT") lines from usernotificationsd and SpringBoard over the last ${MINUTES} minutes;" \
  "$(grep -ci peachofaword "$OUT") name the game"
grep -i peachofaword "$OUT" | cut -c1-260 | head -80
