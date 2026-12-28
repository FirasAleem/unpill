#!/bin/sh
# Unit tests for the rules Unpill follows. Takes a few seconds, needs only the command line
# tools, starts no apps and touches nothing outside a temporary folder.
#
#   ./scripts/test.sh
#
# The files under test are listed here: add a new one if the tests come to need it.
set -e
cd "$(dirname "$0")/.."
./scripts/test-manual-restarts.sh
out=$(mktemp -d "${TMPDIR:-/tmp}/unpill-unit.XXXXXX")
trap 'rm -rf "$out"' EXIT
swiftc -swift-version 5 -target arm64-apple-macos14.0 \
    Sources/Rules.swift Sources/ManagedApp.swift Sources/Launcher.swift Sources/Procs.swift \
    Sources/Strings.swift \
    Tests/main.swift -o "$out/tests"
"$out/tests"

# The list's status messages, removal decision, and localized confirmation.
swiftc -swift-version 5 -target arm64-apple-macos14.0 \
    Sources/Rules.swift Sources/Strings.swift Sources/RowPresentation.swift \
    Tests/RowPresentation/main.swift -o "$out/list-tests"
"$out/list-tests"
