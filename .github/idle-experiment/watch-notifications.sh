#!/bin/bash
#
# Watch a simulator's notification store for the game's reminder, and print
# each time it arrives in a file or leaves one.
#
#   watch-notifications.sh UDID SECONDS [EVERY]
#
# The store is the simulator's data/Library/UserNotifications: one directory
# per app, with DeliveredNotifications.plist behind what Notification Center
# lists, and the pending requests beside it. Polled every EVERY seconds (2 by
# default): a reminder that is tapped leaves Notification Center within
# seconds, as the game clears its delivered reminders whenever it opens, and
# on 4 December a 10-second poll missed one. Throwaway, for #160's experiment.
set -uo pipefail

UDID=$1
LIMIT=$2
EVERY=${3:-2}
STORE=${STORE:-"$HOME/Library/Developer/CoreSimulator/Devices/$UDID/data/Library/UserNotifications"}
TEXT="still on the tree"
prev=" "
start=$(date +%s)
# Stopped by the step that started it, it still says what it last saw.
finish() {
  [ "$prev" = " " ] && prev=" nothing "
  echo "$(date -u +%T) stopped watching; the reminder is in:${prev% }"
  exit 0
}
trap finish TERM INT
echo "$(date -u +%T) watching $STORE every ${EVERY}s for ${LIMIT}s"
while [ $(( $(date +%s) - start )) -lt "$LIMIT" ]; do
  now=" "
  if [ -d "$STORE" ]; then
    while IFS= read -r -d '' f; do
      # The raw bytes too: text inside an archived blob shows in plutil's
      # printout only as hex, and an ASCII string in a binary plist is stored
      # as it reads.
      if grep -qaiF "$TEXT" "$f" || plutil -p "$f" 2>/dev/null | grep -qi "$TEXT"; then
        now="$now${f#"$STORE"/} "
      fi
    done < <(find "$STORE" -name '*.plist' -print0)
  fi
  if [ "$now" != "$prev" ]; then
    for name in $now; do
      case "$prev" in *" $name "*) ;; *) echo "$(date -u +%T) arrived in $name" ;; esac
    done
    for name in $prev; do
      case "$now" in *" $name "*) ;; *) echo "$(date -u +%T) left $name" ;; esac
    done
    prev=$now
  fi
  # In the background, so the trap runs as soon as TERM arrives.
  sleep "$EVERY" & wait $!
done
finish
