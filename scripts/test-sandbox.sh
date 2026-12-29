#!/bin/bash
# Run tests inside a copy of the finished app that has the same entitlements.
set -euo pipefail
cd "$(dirname "$0")/.."
stage="$(mktemp -d "$PWD/.build/sandbox.XXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
copy="$stage/Sparrow Sandbox Test.app"
cp -Rc "Sparrow Hopping.app" "$copy"
exe="$copy/Contents/MacOS/Sparrow Hopping"
plutil -replace CFBundleIdentifier -string watson.sparrow.hopping.test "$copy/Contents/Info.plist"
flags=(-swift-version 5 -target arm64-apple-macos14.0 -module-cache-path .build/module-cache)
core=(mac/{AppName,Language,VoiceBook,Meeting,Diagnostics,Feeder,Engine,Recording,Library,Migration,KeyBackup,Inputs,Audio,Player,Session}.swift)
run() {
    swiftc "${flags[@]}" "${core[@]}" "$1" -o "$exe"
    codesign --force --sign - --timestamp=none --options runtime --entitlements mac/App.entitlements "$copy"
    "$exe" "$copy/Contents/Resources"
}
run tests/SandboxTests.swift
run tests/BundledTests.swift
