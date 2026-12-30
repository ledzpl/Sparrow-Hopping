#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="Sparrow Hopping.app"
archive="Sparrow-Hopping-macOS.zip"
mkdir -p .build
stage="$(mktemp -d "$PWD/.build/package.XXXXXX")"
copy="$stage/오프라인 녹음 시험"
echo "패키지 작업 폴더  $stage"
codesign --verify --deep --strict "$app"
"$app/Contents/Resources/python/bin/python3.13" -I -B -u scripts/archive.py "$app" "$stage/$archive"
echo "ZIP 생성 완료"
mkdir -p "$copy" "$stage/home" "$stage/tmp"
ditto -x -k "$stage/$archive" "$copy"
codesign --verify --deep --strict --verbose=2 "$copy/$app"
r="$copy/$app/Contents/Resources"
env -i HOME="$stage/home" TMPDIR="$stage/tmp" PATH=/usr/bin:/bin "$r/python/bin/python3.13" \
    -I -B -u "$r/engine/main.py" check "$r/models"
HANJARI_RESOURCES="$r" ./scripts/test.sh
codesign --verify --deep --strict "$copy/$app"
mv -f "$stage/$archive" "$archive"
echo "완료  $PWD/$archive"
shasum -a 256 "$archive" | tee "$archive.sha256"
# Only remove the extraction directory created by this run.
"$app/Contents/Resources/python/bin/python3.13" -I -B -c 'import shutil,sys; shutil.rmtree(sys.argv[1])' "$stage"
