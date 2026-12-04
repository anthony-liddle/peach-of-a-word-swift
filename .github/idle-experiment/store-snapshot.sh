#!/bin/bash
#
# What the simulator holds of the game's reminder right now: each file in the
# notification store, and whether its bytes hold the reminder's words; then
# any file under the simulator's Library that does.
#
#   store-snapshot.sh UDID LABEL
#
# Run at the end of a pass, after the test has given up waiting. Throwaway,
# for #160's experiment.
set -uo pipefail

UDID=$1
LABEL=$2
DEV="$HOME/Library/Developer/CoreSimulator/Devices/$UDID/data"
STORE="$DEV/Library/UserNotifications"
TEXT="still on the tree"
echo "$LABEL, $(date -u +%T): the notification store"
if [ -d "$STORE" ]; then
  find "$STORE" -type f | sort | while IFS= read -r f; do
    if grep -qaiF "$TEXT" "$f"; then has="holds it"; else has="-"; fi
    echo "  ${f#"$STORE"/} $(stat -f %z "$f") bytes, $has"
  done
else
  echo "  no store at $STORE"
fi
echo "$LABEL: files under the simulator's Library holding the reminder's words"
grep -rlaiF "$TEXT" "$DEV/Library" 2>/dev/null | sed "s#^$DEV/##" | head -20
echo "  (end)"
