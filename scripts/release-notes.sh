#!/bin/bash
# CHANGELOG.md에서 한 버전의 항목을 뽑아 GitHub 릴리스 본문으로 출력한다.
# 본문은 "What's New", "Download", "Install" 세 구역으로 이루어진다.
# 사용법: scripts/release-notes.sh 1.0.0
set -euo pipefail

# 저장소 루트에서 실행한다.
cd "$(dirname "$0")/.."

VERSION="${1:?사용법: scripts/release-notes.sh <버전>}"
# scripts/make-dmg.sh가 만드는 파일 이름과 같아야 한다.
DMG_NAME="SidecarPivot-macOS-arm64.dmg"

# "## [버전]" 제목 다음 줄부터 다음 버전 제목 앞까지를 뽑는다. 맨 아래의 링크 정의는 뺀다.
NOTES="$(awk -v version="$VERSION" '
    index($0, "## [" version "]") == 1 { found = 1; next }
    found && /^## \[/ { exit }
    found && /^\[[^]]+\]: / { next }
    found { print }
' CHANGELOG.md)"

if [ -z "$(printf '%s' "$NOTES" | tr -d '[:space:]')" ]; then
    echo "CHANGELOG.md에 버전 $VERSION 항목이 없다." >&2
    exit 1
fi

echo "## What's New in v$VERSION"
printf '%s\n' "$NOTES"

# 내려받을 파일과 설치 방법을 덧붙인다.
cat <<EOF

### Download

- **macOS DMG (Apple Silicon)**: \`$DMG_NAME\`

### Install

1. \`$DMG_NAME\`를 연다.
2. 앱을 Applications 폴더로 끌어다 놓는다.
3. 앱을 실행한다. 이 앱은 Apple의 공증을 받지 않았다. macOS가 실행을 막으면 시스템 설정의 개인정보 보호 및 보안에서 "그래도 열기"를 누른다.
4. 세로 모드를 처음 켤 때 화면 기록 권한을 허용하고 앱을 다시 실행한다.
EOF
