#!/bin/bash
#
# Watch a simulator's notification store for the game's reminder, every 10
# seconds, and print each file it appears in the first time it does.
#
#   watch-notifications.sh UDID SECONDS
#
# The store is the simulator's data/Library/UserNotifications: one directory
# per app, with DeliveredNotifications.plist behind what Notification Center
# lists, and the pending requests beside it. Watched while the test runs,
# because the game clears its delivered reminders whenever it opens, and the
# test's last launch opens it. Throwaway, for #160's experiment.
set -uo pipefail

UDID=$1
LIMIT=$2
STORE=${STORE:-"$HOME/Library/Developer/CoreSimulator/Devices/$UDID/data/Library/UserNotifications"}
TEXT="still on the tree"
seen=""
start=$(date +%s)
while [ $(( $(date +%s) - start )) -lt "$LIMIT" ]; do
  if [ -d "$STORE" ]; then
    while IFS= read -r -d '' f; do
      if plutil -p "$f" 2>/dev/null | grep -qi "$TEXT"; then
        name="${f#"$STORE"/}"
        case " $seen " in
          *" $name "*) ;;
          *)
            seen="$seen $name"
            echo "$(date -u +%T) the reminder is in $name"
            plutil -p "$f" | grep -iE "$TEXT|date|identifier|trigger" | head -12 | sed 's/^/    /'
            ;;
        esac
      fi
    done < <(find "$STORE" -name '*.plist' -print0)
  fi
  sleep 10
done
echo "$(date -u +%T) stopped watching after ${LIMIT}s; the reminder was in:${seen:- nothing}"
