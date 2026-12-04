#!/bin/bash
#
# Select the Xcode named in ci_scripts/xcode-version for the rest of the job,
# then check it is that Xcode.
#
#   .github/select-xcode.sh
#
# Writes DEVELOPER_DIR to $GITHUB_ENV, so every later step's xcodebuild, xcrun,
# simctl and swift are that Xcode's.
#
# **Chosen here, because `runs-on` only picks the image.** The `xcode-27` image
# carries Xcode 27.0, 27.1 and 27.2, and its default (27.1 on image
# 20261123) is not the one Xcode Cloud builds with. GitHub's images put each
# Xcode at /Applications/Xcode_<version>.app, which is the path used here; a
# runner without it fails by name, listing what it has.
#
# The check after selecting is ci_scripts/check-xcode.sh, the one
# ci_post_clone.sh runs, so a job that never generates the project (the
# shards) still fails on the wrong Xcode.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(grep -v '^#' "$ROOT/ci_scripts/xcode-version" | sed -n 's/^Xcode //p')"
[ -n "$VERSION" ] || { echo "ci_scripts/xcode-version names no Xcode" >&2; exit 1; }

APP="/Applications/Xcode_${VERSION}.app"
if [ ! -d "$APP" ]; then
  echo "no $APP on this runner (image ${ImageOS:-unknown} ${ImageVersion:-unknown}); it has:" >&2
  ls -d /Applications/Xcode*.app >&2 || true
  exit 1
fi

export DEVELOPER_DIR="$APP/Contents/Developer"
echo "DEVELOPER_DIR=$DEVELOPER_DIR" >> "${GITHUB_ENV:-/dev/null}"
echo "selected $APP on image ${ImageOS:-unknown} ${ImageVersion:-unknown}"
bash "$ROOT/ci_scripts/check-xcode.sh"
