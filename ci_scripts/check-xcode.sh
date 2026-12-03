#!/bin/bash
#
# Is the running Xcode the one named in ci_scripts/xcode-version?
#
#   ci_scripts/check-xcode.sh
#
# Prints both, and exits 1 when they differ. One script for every place that
# asks: ci_post_clone.sh runs it on Xcode Cloud and in the GitHub jobs that
# generate the project, and .github/select-xcode.sh runs it in every GitHub
# job that selects an Xcode. So the check a pull request runs is the one the
# build that ships runs.
#
# Both of the file's lines are compared, the version and the build, so an
# Xcode re-released under the same version is a change too. Lines starting
# with # are notes. Only xcodebuild's own two lines are read from its output,
# in case a machine prints anything else alongside them.
set -euo pipefail

FILE="$(cd "$(dirname "$0")" && pwd)/xcode-version"
[ -f "$FILE" ] || { echo "no $FILE" >&2; exit 1; }
EXPECTED="$(grep -v '^#' "$FILE" | sed '/^[[:space:]]*$/d' || true)"
[ -n "$EXPECTED" ] || { echo "$FILE names no Xcode" >&2; exit 1; }
ACTUAL="$(xcodebuild -version 2>/dev/null | grep -E '^(Xcode |Build version )' || true)"

one_line() { printf '%s' "$1" | tr '\n' ' '; }
echo "expected: $(one_line "$EXPECTED") (ci_scripts/xcode-version)"
echo "running:  $(one_line "${ACTUAL:-no xcodebuild}") at $(xcode-select -p)"

if [ "$ACTUAL" != "$EXPECTED" ]; then
  echo "this is not the Xcode that builds the app"
  exit 1
fi
echo "the Xcode that builds the app"
