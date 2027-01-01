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
mkdir -p "$APP/Contents/MacOS"
cp "$BIN_DIR/SidecarPivot" "$APP/Contents/MacOS/SidecarPivot"
cp Resources/Info.plist "$APP/Contents/Info.plist"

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
