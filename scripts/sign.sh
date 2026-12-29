#!/bin/bash
# Sign an app with a certificate, the way Apple's notary service asks for:  sign.sh APP IDENTITY
# Every program and library inside needs it too, with the hardened runtime and a
# timestamp from Apple. The app comes last, because it seals everything it contains.
set -euo pipefail
cd "$(dirname "$0")/.."
app="$1" identity="$2"
options=(--force --sign "$identity" --timestamp --options runtime)
main="$app/Contents/MacOS/$(plutil -extract CFBundleExecutable raw "$app/Contents/Info.plist")"
./scripts/programs.sh "$app" | grep -vxF "$main" | tr '\n' '\0' |
    xargs -0 -n 25 -P 4 codesign "${options[@]}" --prefix watson.sparrow.hopping.
codesign "${options[@]}" --entitlements mac/App.entitlements "$app"
codesign --verify --deep --strict "$app"
