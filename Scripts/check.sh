#!/bin/bash
#
# The checks to pass before a merge: a build from scratch, every test (specs included), and the
# two library products built for iOS, tvOS, watchOS and visionOS.
#
# GitHub's workflow repeats them only when it is started by hand. Its Xcode is older than the
# local one, so it is the only check of the code behind `#if compiler(>=6.3)`'s `#else`.
#
# Usage: Scripts/check.sh

set -euo pipefail
cd "$(dirname "$0")/.."

swift --version

echo "==> Clean"
swift package clean

echo "==> Tests, with the scenarios in Specs/"
swift test

for platform in iOS tvOS watchOS visionOS; do
    echo "==> Build ($platform)"
    .github/scripts/build-platform.sh "$platform"
done

echo "All checks passed."
