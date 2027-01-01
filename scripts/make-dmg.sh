#!/bin/bash
# 앱 번들을 배포용 디스크 이미지(DMG)로 묶는다.
# 결과물은 build/SidecarPivot-macOS-arm64.dmg 이다.
# 이미지 안에는 앱과 Applications 폴더 바로가기가 들어 있다. 앱을 바로가기로 끌어다 놓으면 설치된다.
set -euo pipefail

# 저장소 루트에서 실행한다.
cd "$(dirname "$0")/.."

APP="build/SidecarPivot.app"
# 파일 이름에 버전 대신 플랫폼을 적는다. 릴리스마다 이름이 같아서 최신 버전의 내려받기 주소가 바뀌지 않는다.
DMG="build/SidecarPivot-macOS-arm64.dmg"

# 앱 번들을 새로 빌드하고 서명한다.
scripts/build-app.sh

# 파일 이름이 Apple Silicon용이라고 말하므로 실행 파일이 실제로 arm64인지 확인한다.
ARCHS="$(lipo -archs "$APP/Contents/MacOS/SidecarPivot")"
if [ "$ARCHS" != "arm64" ]; then
    echo "실행 파일이 arm64가 아니다: $ARCHS" >&2
    exit 1
fi

# 이미지에 담을 내용을 임시 폴더에 모은다. 스크립트가 끝나면 지운다.
STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"

# 압축된 읽기 전용 이미지를 만든다. 같은 이름의 파일이 있으면 덮어쓴다.
# macOS 27은 이 명령이 폐기 예정이라고 경고한다. 이전 macOS에는 대체 명령이 없어서 그대로 쓴다.
rm -f "$DMG"
hdiutil create -volname "Sidecar Pivot" -srcfolder "$STAGING" -format UDZO -ov "$DMG" >/dev/null

# 만든 이미지가 손상되지 않았는지 체크섬으로 확인한다.
hdiutil verify "$DMG" >/dev/null

echo "$DMG"
