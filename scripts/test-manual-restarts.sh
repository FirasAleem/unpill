#!/bin/sh
# All restart and app inputs here are fakes, except a temporary text file with a space and %.
# No apps are opened, terminated, registered, or granted access.
set -eu
cd "$(dirname "$0")/.."
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
swiftc -swift-version 5 -parse-as-library -target arm64-apple-macos14.0 \
    Sources/ManagedApp.swift Sources/RestartPermission.swift Sources/Strings.swift \
    Tests/ManualRestarts/main.swift -o "$out/tests"
"$out/tests"
