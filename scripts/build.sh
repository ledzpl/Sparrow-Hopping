#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/module-cache
flags=(-swift-version 5 -target arm64-apple-macos14.0 -module-cache-path .build/module-cache)
dest="Sparrow Hopping.app"
stage="$(mktemp -d "$PWD/.build/app-stage.XXXXXX")"
bundle="$stage/$dest"
resources="$bundle/Contents/Resources"
mkdir -p "$bundle/Contents/MacOS" "$resources"
cp mac/Info.plist "$bundle/Contents/"
cp -R mac/en.lproj mac/ko.lproj "$resources/"
swiftc "${flags[@]}" -parse-as-library mac/AppName.swift mac/Language.swift mac/Style.swift mac/Pen.swift mac/Sparrow.swift scripts/Icon.swift -o .build/icon
.build/icon "$bundle/Contents/Resources/Sparrow Hopping.icns"
swiftc "${flags[@]}" -module-name SparrowHopping -O -whole-module-optimization mac/*.swift -o "$bundle/Contents/MacOS/Sparrow Hopping"
plutil -lint "$bundle/Contents/Info.plist"
support="$HOME/Library/Application Support/Hanjari"
builder="${HANJARI_PYTHON:-$support/venv-1/bin/python}"
models="${HANJARI_MODELS:-$support/models}"
"$builder" -I -B -u scripts/bundle.py "$models" "$resources"
codesign --force --sign - --timestamp=none "$bundle"
codesign --verify --deep --strict "$bundle"
mkdir -p "$stage/empty-home"
env -i HOME="$stage/empty-home" PATH=/usr/bin:/bin "$resources/python/bin/python3.13" \
    -I -B -u "$resources/engine/main.py" check "$resources/models"
if [ -e "$dest" ]; then
    if [ "$(plutil -extract CFBundleIdentifier raw "$dest/Contents/Info.plist")" != "local.hanjari.meeting" ]; then
        echo "기존 파일 이름을 확인해 주세요." >&2
        exit 1
    fi
    mv "$dest" ".build/previous-$(date +%s)-$$.app"
fi
mv "$bundle" "$dest"
echo "완료  $PWD/$dest"
