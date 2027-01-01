#!/bin/bash
# SwiftPM 릴리스 빌드를 .app 번들로 조립하고 서명한다.
# 결과물은 build/SidecarPivot.app 이다.
set -euo pipefail

# 저장소 루트에서 실행한다.
cd "$(dirname "$0")/.."

APP="build/SidecarPivot.app"
# 서명 인증서 이름. scripts/create-signing-cert.sh가 같은 이름으로 만든다.
IDENTITY="Sidecar Pivot Local Signing"

swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"

# 이전 번들을 지우고 새로 조립한다.
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/SidecarPivot" "$APP/Contents/MacOS/SidecarPivot"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# 빌드 번호는 커밋 수다. 소스의 Info.plist에는 자리만 잡아 두고 번들에 실제 값을 넣는다.
# git 저장소가 아니면 Info.plist의 값을 그대로 쓴다.
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || plutil -extract CFBundleVersion raw Resources/Info.plist)"
plutil -replace CFBundleVersion -string "$BUILD_NUMBER" "$APP/Contents/Info.plist"

# 아이콘 원본(1024픽셀 PNG)을 크기별 그림으로 줄여 icns 파일 하나로 묶는다.
# 원본은 scripts/make-icon.swift가 그린다. 임시 폴더는 스크립트가 끝나면 지운다.
ICON_WORK="$(mktemp -d)"
trap 'rm -rf "$ICON_WORK"' EXIT
ICONSET="$ICON_WORK/AppIcon.iconset"
mkdir -p "$ICONSET"
# 각 줄은 "픽셀 크기 파일 이름"이다. 이름은 iconutil이 정한 규칙을 따른다.
while read -r SIZE NAME; do
    sips -z "$SIZE" "$SIZE" Resources/AppIcon.png --out "$ICONSET/$NAME" >/dev/null
done <<'ICONS'
16 icon_16x16.png
32 icon_16x16@2x.png
32 icon_32x32.png
64 icon_32x32@2x.png
128 icon_128x128.png
256 icon_128x128@2x.png
256 icon_256x256.png
512 icon_256x256@2x.png
512 icon_512x512.png
1024 icon_512x512@2x.png
ICONS
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# 자동 업데이트 프레임워크 Sparkle을 번들에 넣는다. 프레임워크 안의 심볼릭 링크를 보존하려고 ditto로 복사한다.
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
mkdir -p "$APP/Contents/Frameworks"
ditto "$BIN_DIR/Sparkle.framework" "$SPARKLE"
# XPC 서비스는 샌드박스를 쓰는 앱에만 필요하다. 헤더와 모듈 정의는 빌드할 때만 쓴다.
for NAME in XPCServices Headers PrivateHeaders Modules; do
    rm -rf "$SPARKLE/Versions/Current/$NAME" "$SPARKLE/$NAME"
done
# 내용을 뺐으므로 프레임워크의 서명을 다시 만든다. 인증서 없이 ad-hoc으로 서명한다.
# 프레임워크 안의 Autoupdate와 Updater.app은 Sparkle이 배포한 ad-hoc 서명을 그대로 둔다.
# 앱 번들의 서명이 이 프레임워크의 해시를 포함하므로, 인증서는 앱 번들에만 쓰면 된다.
# 키체인의 키를 쓰는 서명이 한 번이라 키 사용을 묻는 창도 한 번만 뜬다.
codesign --force --sign - "$SPARKLE"

# 자체 서명 인증서가 있으면 그 인증서로 서명한다.
# macOS는 권한을 "번들 식별자와 인증서"로 기억하므로 다시 빌드해도 화면 기록 권한이 유지된다.
if security find-identity -p codesigning | grep -q "\"$IDENTITY\""; then
    codesign --force --sign "$IDENTITY" "$APP"
else
    # 인증서가 없으면 ad-hoc 서명한다. 이때는 빌드마다 코드 해시가 바뀌어 권한을 다시 허용해야 한다.
    echo "서명 인증서가 없어 ad-hoc 서명한다. scripts/create-signing-cert.sh로 인증서를 만들 수 있다."
    codesign --force --sign - "$APP"
fi

echo "$APP"
