#!/bin/bash
# 자동 업데이트가 읽는 피드(appcast.xml)를 만든다.
# 결과물은 build/appcast.xml 이다. 피드는 DMG 하나를 가리키고 그 DMG의 EdDSA 서명을 담는다.
# 사용법: scripts/make-appcast.sh v1.3.0
# 먼저 scripts/make-dmg.sh로 DMG를 만들어 둔다.
# 개인 키는 환경 변수 SPARKLE_PRIVATE_KEY에서 읽는다. 환경 변수가 없으면 로그인 키체인에서 읽는다.
set -euo pipefail

# 저장소 루트에서 실행한다.
cd "$(dirname "$0")/.."

TAG="${1:?사용법: scripts/make-appcast.sh <태그>}"
# scripts/make-dmg.sh가 만드는 파일이다.
DMG="build/SidecarPivot-macOS-arm64.dmg"
APPCAST="$PWD/build/appcast.xml"
# Sparkle 패키지에 들어 있는 도구다. swift build가 패키지와 함께 내려받는다.
GENERATE_APPCAST=".build/artifacts/sparkle/Sparkle/bin/generate_appcast"
# 릴리스에 첨부한 파일의 주소는 이 주소 뒤에 파일 이름을 붙인 것이다.
DOWNLOAD_PREFIX="https://github.com/tylee-yeonge/sidecar-pivot/releases/download/$TAG/"

if [ ! -f "$DMG" ]; then
    echo "DMG가 없다: $DMG. scripts/make-dmg.sh를 먼저 실행한다." >&2
    exit 1
fi
if [ ! -x "$GENERATE_APPCAST" ]; then
    echo "Sparkle 도구가 없다: $GENERATE_APPCAST. swift build를 먼저 실행한다." >&2
    exit 1
fi

# generate_appcast는 폴더 안의 업데이트 파일을 모두 피드에 넣는다. DMG 하나만 든 임시 폴더를 쓴다.
# 임시 폴더는 스크립트가 끝나면 지운다.
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cp "$DMG" "$WORK/"

rm -f "$APPCAST"
if [ -n "${SPARKLE_PRIVATE_KEY:-}" ]; then
    # 키를 명령 인자나 파일로 남기지 않고 표준 입력으로 넘긴다.
    printf '%s' "$SPARKLE_PRIVATE_KEY" \
        | "$GENERATE_APPCAST" --ed-key-file - --download-url-prefix "$DOWNLOAD_PREFIX" -o "$APPCAST" "$WORK"
else
    "$GENERATE_APPCAST" --download-url-prefix "$DOWNLOAD_PREFIX" -o "$APPCAST" "$WORK"
fi

# 피드에 서명이 없으면 앱이 업데이트를 거부한다. 서명이 들어갔는지 확인한다.
if ! grep -q 'sparkle:edSignature="' "$APPCAST"; then
    echo "피드에 EdDSA 서명이 없다: $APPCAST" >&2
    exit 1
fi

echo "build/appcast.xml"
