#!/bin/bash
# 앱 번들을 배포용 디스크 이미지(DMG)로 묶는다.
# 결과물은 build/SidecarPivot-<버전>.dmg 이다.
# 이미지 안에는 앱과 Applications 폴더 바로가기가 들어 있다. 앱을 바로가기로 끌어다 놓으면 설치된다.
set -euo pipefail

# 저장소 루트에서 실행한다.
cd "$(dirname "$0")/.."

APP="build/SidecarPivot.app"

# 앱 번들을 새로 빌드하고 서명한다.
scripts/build-app.sh

# 버전은 번들의 Info.plist에서 읽는다. 파일 이름과 앱의 버전이 어긋나지 않는다.
VERSION="$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")"
DMG="build/SidecarPivot-$VERSION.dmg"

# 이미지에 담을 내용을 임시 폴더에 모은다. 스크립트가 끝나면 지운다.
STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"

# 압축된 읽기 전용 이미지를 만든다. 같은 이름의 파일이 있으면 덮어쓴다.
# macOS 27은 이 명령이 폐기 예정이라고 경고한다. 이전 macOS에는 대체 명령이 없어서 그대로 쓴다.
rm -f "$DMG"
hdiutil create -volname "Sidecar Pivot $VERSION" -srcfolder "$STAGING" -format UDZO -ov "$DMG" >/dev/null

echo "$DMG"
