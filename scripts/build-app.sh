#!/bin/bash
# SwiftPM 릴리스 빌드를 .app 번들로 조립하고 ad-hoc 서명한다.
# 결과물은 build/SidecarPivot.app 이다.
set -euo pipefail

# 저장소 루트에서 실행한다.
cd "$(dirname "$0")/.."

APP="build/SidecarPivot.app"

swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"

# 이전 번들을 지우고 새로 조립한다.
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN_DIR/SidecarPivot" "$APP/Contents/MacOS/SidecarPivot"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# 서명 인증서가 없으므로 ad-hoc 서명한다.
# 빌드마다 코드 해시가 바뀌어 화면 기록 권한을 다시 허용해야 한다.
codesign --force --sign - "$APP"

echo "$APP"
