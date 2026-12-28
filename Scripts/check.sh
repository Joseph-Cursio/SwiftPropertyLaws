#!/usr/bin/env bash
#
# The checks to pass before a merge: SwiftLint, a build from scratch, the unit tests, the specs, unused imports,
# SwiftLint's other analyzer rules, and the two library products built for iOS, tvOS, watchOS and visionOS.
#
# GitHub's workflow repeats the builds, the tests and the specs, but only when it is started by hand. Its Xcode is older
# than the local one, so it is the only check of the code behind `#if compiler(>=6.3)`'s `#else`.
#
# Every step runs, whatever the ones before it found, but those that need the build are left out if it fails. It exits
# with 1 if any step failed. Each step's output is kept in .build/check-logs.
#
# Usage: Scripts/check.sh

set -uo pipefail
cd "$(dirname "$0")/.." || exit 2

# Without the shared configuration, SwiftLint only warns, and lints with its own default rules.
if [ ! -f ../SwiftLintConfig/.swiftlint.yml ]; then
    echo "error: SwiftLint's rules aren't at ../SwiftLintConfig. To get them:" >&2
    echo "  git clone https://github.com/Joseph-Cursio/SwiftLintConfig.git ../SwiftLintConfig" >&2
    exit 2
fi
swift --version 2>&1 | head -n 1
echo "Cleaning."
swift package clean || exit 2
logs="$PWD/.build/check-logs"
rm -rf "$logs"
mkdir -p "$logs"
failed=()

# step <name> <command>…: runs the command with its output in the step's log, and says how it went.
step() {
    local name=$1 started=$SECONDS status=0
    local log="$logs/${name// /-}.log"
    shift
    printf '%s… ' "$name"
    "$@" > "$log" 2>&1 || status=$?
    local took=$((SECONDS - started))
    if [ "$status" = 0 ]; then
        printf 'passed (%dm%02ds)\n' $((took / 60)) $((took % 60))
        return 0
    fi
    printf 'FAILED (%dm%02ds)\n' $((took / 60)) $((took % 60))
    grep -E 'error:|warning: .*\(|Test Case .* failed|recorded an issue' "$log" | head -n 20 || true
    echo "  All of it: $log"
    failed+=("$name")
    return 1
}

# The analyzer reads each file's compile command from the build's log, and a build prints one only for the files it
# compiles. So every Swift file is marked as changed first, in case cleaning left any of them built.
build() {
    git ls-files -z --cached --others --exclude-standard -- '*.swift' | xargs -0 touch -c
    swift build --build-tests -v --disable-experimental-prebuilts
}

# tests <pattern> <argument>…: `swift test` exits with 0 when nothing matches, so the pattern must be in its output.
tests() {
    local pattern=$1 output status
    shift
    output=$(mktemp)
    swift test --skip-build --disable-experimental-prebuilts "$@" 2>&1 | tee "$output"
    status=${PIPESTATUS[0]}
    if [ "$status" = 0 ] && ! grep -qE "$pattern" "$output"; then
        echo "error: no tests ran for $*."
        status=1
    fi
    rm -f "$output"
    return "$status"
}

# In the files changed since the branch left main, and those not committed yet.
unused_imports() {
    local base
    base=$(git merge-base origin/main HEAD) || return 1
    Scripts/swiftlint-analyze.sh "$logs/build.log" unused_import changed-since "$base" --jobs "$(sysctl -n hw.ncpu)"
}

# The shared configuration's other analyzer rules, over every file. Each on its own, as SwiftLint 0.65.1 crashes
# running several at once. typesafe_array_init looks at one file at a time, so it can share out the files.
analyzer_rules() {
    local rules rule jobs status=0
    rules=$(awk '/^analyzer_rules:/ { f = 1; next } /^[^ #]/ { f = 0 } f && $1 == "-" && $2 != "unused_import" { print $2 }' \
        ../SwiftLintConfig/.swiftlint.yml)
    [ -n "$rules" ] || { echo "error: no analyzer_rules in ../SwiftLintConfig/.swiftlint.yml."; return 1; }
    for rule in $rules; do
        jobs=()
        [ "$rule" != typesafe_array_init ] || jobs=(--jobs "$(sysctl -n hw.ncpu)")
        Scripts/swiftlint-analyze.sh "$logs/build.log" "$rule" all ${jobs[@]+"${jobs[@]}"} || status=1
    done
    return "$status"
}

# The baseline holds the 65 findings that wait for the next major version, as mending them changes the public API
# (CLAUDE.md), so only a new one fails. SwiftLint 0.65.1 doesn't match it in a checkout under /tmp.
step 'SwiftLint' swiftlint lint --strict --baseline .swiftlint-baseline.json
if step 'build' build; then
    step 'unit tests' tests 'Test run with [1-9][0-9]* tests?' --skip '^LawSpecs\.'
    step 'specs' tests 'Test scenario\(_:\) with [1-9][0-9]* test cases? passed' --filter '^LawSpecs\.'
    step 'unused imports' unused_imports
    step 'analyzer rules' analyzer_rules
fi
for platform in iOS tvOS watchOS visionOS; do
    step "$platform build" .github/scripts/build-platform.sh "$platform"
done

if [ ${#failed[@]} -gt 0 ]; then
    echo "Failed: $(IFS=,; echo "${failed[*]}" | sed 's/,/, /g')"
    exit 1
fi
echo "All checks passed."
