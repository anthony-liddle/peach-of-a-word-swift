#!/bin/bash
#
# One pass of the experiment: the given classes on the simulator, with the
# notification store watched throughout, then what iOS logged and holds.
#
#   pass.sh UDID LABEL CLASS...
#
# **Never stops early.** A failing test is the case this exists for, so
# nothing here may end the step before the log is read: no -e (GitHub runs a
# step under bash -e, and on 4 December a failing xcodebuild ended the step
# before anything after it ran). Exits 0; the pass's result is printed.
# XCODEBUILD overrides the wrapper, to try the failing path by hand.
set +e -u -o pipefail

UDID=$1
LABEL=$2
shift 2
HERE=$(dirname "$0")
TMP=${RUNNER_TEMP:-/tmp}
XCODEBUILD=${XCODEBUILD:-"$HERE/../xcodebuild.sh"}
XCTESTRUN=$(ls "$TMP"/dd/Build/Products/*.xctestrun 2>/dev/null | head -1)
ONLY=()
for class in "$@"; do ONLY+=("-only-testing:PeachOfAWordUITests/$class"); done

"$HERE/watch-notifications.sh" "$UDID" 3600 2 > "$TMP/$LABEL-store.txt" 2>&1 &
WATCHER=$!
echo "$LABEL starts $(date -u +%T)"
rc=0
"$XCODEBUILD" test-without-building \
  -xctestrun "$XCTESTRUN" \
  -destination "id=$UDID" \
  "${ONLY[@]}" \
  -resultBundlePath "$TMP/$LABEL.xcresult" > "$TMP/$LABEL.log" 2>&1 || rc=$?
echo "$LABEL ends $(date -u +%T), xcodebuild exit $rc"
echo "$(grep -cE "Test Case '.*' passed" "$TMP/$LABEL.log") passed," \
  "$(grep -cE "Test Case '.*' failed" "$TMP/$LABEL.log") failed"
grep -E "Test Case '.*' failed|: error: |ReminderEndToEnd:" "$TMP/$LABEL.log" | cut -c1-300 | head -12

"$HERE/reminder-log.sh" "$UDID" "$LABEL" 7
"$HERE/store-snapshot.sh" "$UDID" "$LABEL"

kill "$WATCHER" 2>/dev/null
wait "$WATCHER" 2>/dev/null
echo "$LABEL, the store every 2 seconds:"
cat "$TMP/$LABEL-store.txt"
exit 0
