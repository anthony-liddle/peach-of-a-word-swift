#!/usr/bin/env python3
"""One pass's launches, from an xcodebuild log: how long each took to go idle.

    measure.py LABEL LOG

Prints the launches, the median and 90th percentile from "Setting up
automation session" to "Wait for ... to idle", the runtime warnings that name
UI unresponsiveness, and the tests' results and time. Throwaway, for #160's
experiment on whether the audio session is what makes iOS 27.2 slow to idle.
"""

import re
import statistics
import sys

label, path = sys.argv[1], sys.argv[2]
launch = setup = None
setup_times, idle_times = [], []
warnings = 0
results = {"passed": 0, "failed": 0, "skipped": 0}
test_time = 0.0
for line in open(path, errors="replace"):
    if "can lead to UI unresponsiveness" in line:
        warnings += 1
    m = re.search(r"Test Case '-\[\S+ \w+\]' (passed|failed|skipped) \(([0-9.]+) seconds\)", line)
    if m:
        results[m.group(1)] += 1
        test_time += float(m.group(2))
    m = re.search(r"t =\s+([0-9.]+)s\s+(.*)$", line)
    if not m:
        continue
    t, what = float(m.group(1)), m.group(2).strip()
    if what.startswith("Launch com.anthonyliddle"):
        launch, setup = t, None
    elif what.startswith("Setting up automation session") and launch is not None:
        setup = t
    elif what.startswith("Wait for com.anthonyliddle.peachofaword to idle") and launch is not None:
        if setup is not None:
            setup_times.append(setup - launch)
            idle_times.append(t - setup)
        launch = None

if not idle_times:
    print(f"{label}: no launches found")
    sys.exit(1)
idle_sorted = sorted(idle_times)
print(
    f"{label}: {len(idle_times)} launches, session to idle median "
    f"{statistics.median(idle_times):.1f}s, p90 {idle_sorted[int(len(idle_sorted) * 0.9)]:.1f}s; "
    f"launch to session median {statistics.median(setup_times):.1f}s; "
    f"unresponsiveness warnings {warnings}; tests {results}, {test_time:.0f}s"
)
