#!/usr/bin/env bash
#
# Builds the two library products for one Apple platform, as CI does.
#
# Usage:  .github/scripts/build-platform.sh iOS|tvOS|watchOS|visionOS

set -euo pipefail

platform="${1:?usage: build-platform.sh iOS|tvOS|watchOS|visionOS}"

for scheme in PropertyLawKit PropertyLawMacro; do
  xcodebuild build \
    -scheme "$scheme" \
    -destination "generic/platform=$platform" \
    -skipMacroValidation \
    -skipPackagePluginValidation \
    CODE_SIGNING_ALLOWED=NO
done
