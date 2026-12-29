#!/bin/bash
# Let Apple check the app and attach the result, so other Macs open it without a warning.
#   SPARROW_IDENTITY="Developer ID Application: ..." ./scripts/build.sh
#   SPARROW_NOTARY=profile ./scripts/notarize.sh     uploads the app to Apple
#   ./scripts/package.sh
# Make the profile once with  xcrun notarytool store-credentials
# --check  only looks for what Apple would refuse. It uploads nothing.
set -euo pipefail
cd "$(dirname "$0")/.."
app="Sparrow Hopping.app"
only=""
for argument in "$@"; do
    case "$argument" in --check) only=1 ;; *) app="$argument" ;; esac
done
codesign --verify --deep --strict "$app"
total=0 refused=0
while IFS= read -r program; do
    total=$((total + 1))
    about="$(codesign -dvv "$program" 2>&1)" || about=""
    if ! grep -q "^Authority=Developer ID Application" <<<"$about" || ! grep -q "^Timestamp=" <<<"$about" ||
        ! grep -qE "flags=0x[0-9a-f]+\([^)]*runtime" <<<"$about"; then
        refused=$((refused + 1))
        [ "$refused" -gt 3 ] || echo "서명 부족  ${program#"$app"/}" >&2
    fi
done < <(./scripts/programs.sh "$app")
if [ "$total" -eq 0 ] || [ "$refused" -gt 0 ]; then
    echo "프로그램 ${total}개 중 ${refused}개에 Developer ID 서명, 타임스탬프 또는 강화된 런타임이 없습니다." >&2
    echo "SPARROW_IDENTITY에 Developer ID Application 인증서 이름을 넣고 build.sh를 다시 실행하세요." >&2
    exit 1
fi
echo "프로그램 ${total}개의 서명 확인"
[ -z "$only" ] || exit 0
[ -n "${SPARROW_NOTARY:-}" ] || { echo "SPARROW_NOTARY에 notarytool 프로필 이름을 넣으세요." >&2; exit 1; }
mkdir -p .build
stage="$(mktemp -d "$PWD/.build/notary.XXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
ditto -c -k --keepParent "$app" "$stage/app.zip"
xcrun notarytool submit "$stage/app.zip" --keychain-profile "$SPARROW_NOTARY" --wait | tee "$stage/answer"
grep -q "status: Accepted" "$stage/answer" || { echo "Apple이 공증을 거절했습니다. 위의 id로 xcrun notarytool log를 확인하세요." >&2; exit 1; }
xcrun stapler staple "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose=2 "$app"
echo "공증 완료.  ./scripts/package.sh 를 실행하세요."
