#!/bin/bash
#
# The UDID of the first available iPhone simulator on the iOS runtime of the
# selected Xcode's simulator SDK, or nothing if there is none yet.
#
#   UDID=$(.github/iphone.sh)        # the SDK's runtime, iOS 27.2 for Xcode 27.2
#   UDID=$(.github/iphone.sh 27.0)   # another runtime, to try this by hand
#
# Says on stderr which iPhone it chose, and on which runtime.
#
# **The runtime is chosen; the first one listed is not.** Until 1.5 the jobs
# took the first iPhone `simctl` listed, which on `macos-26` was on iOS 26.2,
# the oldest runtime on the image. On `xcode-27` the first would be on iOS
# 27.0. The UI tests run on the runtime of the SDK that builds the app.
#
# **Within it, still the first iPhone listed,** rather than one named: a name
# is a guess about a machine image that changes without notice. Read from
# `simctl`'s JSON, keyed by runtime, so a device name with brackets in it can't
# be mistaken for its UDID.
set -euo pipefail

RUNTIME=${1:-$(xcrun --sdk iphonesimulator --show-sdk-version)}
xcrun simctl list devices available -j | python3 -c '
import json, sys
want = "SimRuntime.iOS-" + sys.argv[1].replace(".", "-")
for runtime, devices in json.load(sys.stdin)["devices"].items():
    if not runtime.endswith(want):
        continue
    for d in devices:
        if d["name"].startswith("iPhone") and d.get("isAvailable", True):
            print(d["udid"])
            print("using %s (%s) on iOS %s" % (d["name"], d["udid"], sys.argv[1]), file=sys.stderr)
            sys.exit()
print("no available iPhone on iOS %s" % sys.argv[1], file=sys.stderr)
' "$RUNTIME"
