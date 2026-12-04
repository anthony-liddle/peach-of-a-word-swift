#!/bin/bash
#
# The UDID of the iPhone the UI tests run on: the one named below, on the iOS
# runtime of the selected Xcode's simulator SDK.
#
#   UDID=$(.github/iphone.sh)        # the iPhone 18 Pro, on iOS 27.2 for Xcode 27.2
#   UDID=$(.github/iphone.sh 27.0)   # on another runtime, to try this by hand
#
# Says on stderr which iPhone it chose, and on which runtime.
#
# **Named, so changing the test device is a commit,** like the Xcode in
# ci_scripts/xcode-version. Until 1.5 the jobs took the first iPhone `simctl`
# listed: an iPhone 17 Pro, on iOS 26.2, the oldest runtime on `macos-26`. On
# `xcode-27` the first on iOS 27.2 is an iPhone 18 Pro Max, chosen by nothing
# but the image's order.
#
# **Missing is a failure, not a fallback.** If the runtime has no iPhone of
# this name, this exits 1 listing the iPhones it does have, so the device only
# changes when this line does.
#
# The runtime is the SDK's, matched exactly: `xcode-27` also carries an iOS
# 27.2 runtime for one device only (`iOS-27-2-iPhone19-4`), which this skips.
# Read from `simctl`'s JSON, so a device name with brackets in it can't be
# mistaken for its UDID.
set -euo pipefail

IPHONE="iPhone 18 Pro"

RUNTIME=${1:-$(xcrun --sdk iphonesimulator --show-sdk-version)}
xcrun simctl list devices available -j | python3 -c '
import json, sys
name, version = sys.argv[1], sys.argv[2]
want = "SimRuntime.iOS-" + version.replace(".", "-")
iphones = []
for runtime, devices in json.load(sys.stdin)["devices"].items():
    if not runtime.endswith(want):
        continue
    for d in devices:
        if not d["name"].startswith("iPhone") or not d.get("isAvailable", True):
            continue
        if d["name"] == name:
            print(d["udid"])
            print("using %s (%s) on iOS %s" % (name, d["udid"], version), file=sys.stderr)
            sys.exit()
        iphones.append(d["name"])
print("no %s on iOS %s. The iPhones it has: %s. To test on another, change"
      " IPHONE in .github/iphone.sh." % (name, version, ", ".join(iphones) or "none"),
      file=sys.stderr)
sys.exit(1)
' "$IPHONE" "$RUNTIME"
