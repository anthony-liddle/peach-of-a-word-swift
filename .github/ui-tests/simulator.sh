#!/bin/bash
#
# Boot the runner's first iPhone simulator, optionally move its time zone, and
# launch the app on it once through XCUITest, before any counted test.
#
#   .github/ui-tests/simulator.sh <Build/Products dir> [zone]
#
# Writes UDID=<the simulator> to $GITHUB_ENV for the steps after it.
#
# **The warm-up is the point.** A freshly booted simulator's first launch under
# XCUITest has missed its 60 seconds ("Timed out while launching application
# via Xcode"): on 22 and 27 October 2026 in the single job, and on 29 October
# in a shard. Every later launch in a run takes 2 to 3 seconds, and each shard
# boots its own simulator, so each would have that first launch.
#
# **Through XCUITest, because a plain launch did not warm it.** The first
# version installed and launched the app with `simctl`. On 29 October its
# launch took 7 seconds, and the shard's first test still timed out launching
# the app, so what is cold is XCUITest's path to the app, not the app. Now one
# short test runs in a session of its own (`plan.py warm-up` names it), its
# result set aside: its launch pays whatever is cold, and if that takes past
# 60 seconds, the miss is the warm-up's, not a counted test's. It fails this
# step only if it ran nothing, which would mean the class was renamed and the
# warm-up had quietly stopped warming.
#
# The simulator is the iPhone `.github/iphone.sh` names, on the runtime of the
# selected Xcode's SDK. UDID in the environment overrides it: the iOS 26 job
# passes the iPhone it created, and by hand it tries a chosen simulator.
set -euo pipefail

PRODUCTS=${1:?usage: simulator.sh <Build/Products dir> [zone]}
ZONE=${2:-}
PLAN="$(dirname "$0")/plan.py"

UDID=${UDID:-$("$(dirname "$0")/../iphone.sh")}
if [ -z "$UDID" ]; then
  echo "no iPhone simulator available on this runner" >&2
  xcrun simctl list devices available >&2
  exit 1
fi
echo "using simulator $UDID"
echo "UDID=$UDID" >> "${GITHUB_ENV:-/dev/null}"

# `boot` returns before the simulator is usable; `bootstatus -b` waits until it
# is. Already booted is not an error.
start=$(date +%s)
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
echo "booted in $(( $(date +%s) - start ))s"

# The screen the tests will see, measured rather than assumed from the name:
# Xcode 27's device profiles don't carry it.
SHOT="${RUNNER_TEMP:-/tmp}/screen-$UDID.png"
if xcrun simctl io "$UDID" screenshot "$SHOT" >/dev/null 2>&1; then
  echo "screen $(sips -g pixelWidth -g pixelHeight "$SHOT" \
    | awk '/pixelWidth/ {w = $2} /pixelHeight/ {h = $2} END {print w " by " h}') pixels"
fi
# And the machine under it, since images differ in what they run on: on #160's
# first run, every launch took three times as long to idle on `xcode-27`.
echo "runner $(sysctl -n hw.ncpu) cores, $(( $(sysctl -n hw.memsize) / 1073741824 )) GB"

# `launchctl setenv` inside the simulator, because a job-level `TZ` does not
# reach a simulator process. Both the app and the test runner inherit it,
# including apps XCUITest launches. Before the warm-up, so it runs in the zone.
if [ -n "$ZONE" ]; then
  xcrun simctl spawn "$UDID" launchctl setenv TZ "$ZONE"
  echo "simulator zone $ZONE"
fi

# Through `.github/xcodebuild.sh`, like every `xcodebuild` that names a
# simulator: one that finds none would run nothing, and `warmed` below would
# fail the step. Its output goes to a file, so a retry's warning is passed on
# from there.
WARM="${RUNNER_TEMP:-/tmp}/ui-test-warm-up.xcresult"
rm -rf "$WARM"
start=$(date +%s)
"$(dirname "$0")/../xcodebuild.sh" test-without-building \
  -xctestrun "$(ls "$PRODUCTS"/*.xctestrun | head -1)" \
  -destination "id=$UDID" \
  -only-testing:"PeachOfAWordUITests/$(python3 "$PLAN" warm-up)" \
  -resultBundlePath "$WARM" > "$WARM.log" 2>&1 \
  || warm_failed=1
# **A failed warm-up always shows why.** Its errors if it printed any, and
# otherwise the end of its log. Until #160 this only grepped for errors, and
# a warm-up that failed without one ended the script on the grep's no-match,
# under pipefail, before `warmed` below could say whether anything ran: the
# shard failed with nothing to read.
if [ -n "${warm_failed:-}" ]; then
  echo "the warm-up's test did not pass, which counts for nothing:"
  if grep -qE ": error: " "$WARM.log"; then
    grep -E ": error: " "$WARM.log" | cut -c1-300 | head -3
  else
    echo "no error line; the end of its log:"
    tail -n 30 "$WARM.log" | cut -c1-300
  fi
fi
grep -E '^::warning' "$WARM.log" || true
echo "warm-up session took $(( $(date +%s) - start ))s"
python3 "$PLAN" warmed "$WARM"
