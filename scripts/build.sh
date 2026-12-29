#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/module-cache
if [ ! -x "${HANJARI_PYTHON:-.runtime/venv/bin/python}" ] || [ ! -d "${HANJARI_MODELS:-.runtime/models}" ]; then
    echo "먼저 ./scripts/bootstrap.sh 를 실행하세요." >&2
    exit 1
fi
flags=(-swift-version 5 -target arm64-apple-macos14.0 -module-cache-path .build/module-cache)
dest="Sparrow Hopping.app"
stage="$(mktemp -d "$PWD/.build/app-stage.XXXXXX")"
bundle="$stage/$dest"
resources="$bundle/Contents/Resources"
mkdir -p "$bundle/Contents/MacOS" "$resources"
cp mac/Info.plist "$bundle/Contents/"
# The local log names the exact source of a build.
commit="$(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
[ -z "$(git status --porcelain -- mac engine scripts 2>/dev/null)" ] || commit="$commit+"
plutil -insert SparrowCommit -string "$commit" "$bundle/Contents/Info.plist"
cp -R mac/en.lproj mac/ko.lproj "$resources/"
swiftc "${flags[@]}" -parse-as-library mac/AppName.swift mac/Language.swift mac/Style.swift mac/Pen.swift mac/Sparrow.swift scripts/Icon.swift -o .build/icon
.build/icon "$bundle/Contents/Resources/Sparrow Hopping.icns"
swiftc "${flags[@]}" -module-name SparrowHopping -O -whole-module-optimization mac/*.swift -o "$bundle/Contents/MacOS/Sparrow Hopping"
plutil -lint "$bundle/Contents/Info.plist"
builder="${HANJARI_PYTHON:-.runtime/venv/bin/python}"
models="${HANJARI_MODELS:-.runtime/models}"
"$builder" -I -B -u scripts/bundle.py "$models" "$resources"
# The sandbox has no network permission, and the engine inherits it.
# SPARROW_IDENTITY can name a certificate. Without one the signature is local.
if [ -n "${SPARROW_IDENTITY:-}" ]; then
    ./scripts/sign.sh "$bundle" "$SPARROW_IDENTITY"
else
    codesign --force --sign - --timestamp=none --options runtime --entitlements mac/App.entitlements "$bundle"
fi
codesign --verify --deep --strict "$bundle"
mkdir -p "$stage/empty-home"
env -i HOME="$stage/empty-home" PATH=/usr/bin:/bin "$resources/python/bin/python3.13" \
    -I -B -u "$resources/engine/main.py" check "$resources/models"
# local.hanjari.meeting is this app up to 0.9.
ours() {
    case "$(plutil -extract CFBundleIdentifier raw "$1/Contents/Info.plist" 2>/dev/null)" in
        watson.sparrow.hopping | local.hanjari.meeting) return 0 ;;
        *) return 1 ;;
    esac
}
previous=""
if [ -e "$dest" ]; then
    if ! ours "$dest"; then
        echo "기존 파일 이름을 확인해 주세요." >&2
        exit 1
    fi
    previous=".build/previous-$(date +%s)-$$.app"
    mv "$dest" "$previous"
fi
mv "$bundle" "$dest"
# Each copy holds the models (1.8 GB). Once the new app is in place, keep only the one it replaced.
if [ -n "$previous" ]; then
    for old in .build/previous-*.app; do
        [ "$old" = "$previous" ] && continue
        ours "$old" || continue
        rm -rf -- "$old" || echo "이전 앱을 지우지 못했습니다.  $old" >&2
    done
fi
echo "완료  $PWD/$dest"
