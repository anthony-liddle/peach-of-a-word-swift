#!/bin/bash
#
# The simulator's notification log over the last few minutes, kept whole,
# and its decisive lines about the game's reminders printed.
#
#   reminder-log.sh UDID LABEL [MINUTES]
#
# Run right after a pass that ends with `ReminderEndToEnd`, so the window
# holds that test. On iOS 27, SpringBoard schedules a local notification and
# logs "Persistent timer fired" and "Deliver local notification <id>" when
# it delivers one (seen on a 27.0 simulator on 4 December), so the log says
# in iOS's own words whether the reminder was delivered. Writes
# $RUNNER_TEMP/LABEL-system.log. Throwaway, for #160's experiment.
set -uo pipefail

UDID=$1
LABEL=$2
MINUTES=${3:-6}
OUT="${RUNNER_TEMP:-/tmp}/$LABEL-system.log"
xcrun simctl spawn "$UDID" log show --last "${MINUTES}m" --style compact --info --debug \
  --predicate 'subsystem == "com.apple.UserNotifications" OR subsystem == "com.apple.usernotificationsd" OR subsystem == "com.apple.BulletinBoard" OR subsystem == "com.apple.PersistentConnection"' \
  > "$OUT" 2>&1
GAME='\[com\.anthonyliddle\.peachofaword\]|persistentTimer\.com\.anthonyliddle\.peachofaword'
DECISIVE='Persistent timer fired|Deliver local notification|Expiring out'
# Each reschedule logs a timer for every pending request; the last says when
# the next one fires. And the game clears its delivered reminders on every
# launch: one DataStore line each.
TIMER='Scheduling persistent timer for next local notification'
CLEAR='DataStore\] \[com\.anthonyliddle\.peachofaword\] Remove all delivered'
echo "$LABEL: $(wc -l < "$OUT") lines of the notification log over the last ${MINUTES} minutes;" \
  "$(grep -E "$GAME" "$OUT" | grep -c "Deliver local notification") deliveries of the game's," \
  "$(grep -cE "$CLEAR" "$OUT") clears by the game as it opened"
grep -E "$GAME" "$OUT" | grep -E "$DECISIVE" | cut -c1-240 | head -20
echo "the last timer set:"
grep -E "$GAME" "$OUT" | grep "$TIMER" | cut -c1-240 | tail -1
echo "the last clears:"
grep -E "$CLEAR" "$OUT" | cut -c1-23 | tail -4
