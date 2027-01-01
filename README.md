<div align="center">
  <img src="Resources/AppIcon.png" width="110" alt="Sidecar Pivot 아이콘" />

  # Sidecar Pivot

  ### Sidecar로 연결한 아이패드를 세로로 세워 쓰는 macOS 메뉴바 앱

  **아이패드를 세로로 세우면 화면도 세로가 된다.** macOS는 Sidecar 화면을 가로로만 보낸다. 이 앱은 세로 화면을 하나 만들고, 그 화면을 90도 돌려 아이패드에 그린다.

  [![Download](https://img.shields.io/github/v/release/tylee-yeonge/sidecar-pivot?label=DMG%20%EB%82%B4%EB%A0%A4%EB%B0%9B%EA%B8%B0&style=for-the-badge&color=0b7285)](https://github.com/tylee-yeonge/sidecar-pivot/releases/latest)

  ![platform](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)
  ![swift](https://img.shields.io/badge/swift-6-F05138?logo=swift&logoColor=white)
  ![binary](https://img.shields.io/badge/binary-Apple%20Silicon-blue)
  [![license](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
  [![Release DMG](https://github.com/tylee-yeonge/sidecar-pivot/actions/workflows/release.yml/badge.svg)](https://github.com/tylee-yeonge/sidecar-pivot/actions/workflows/release.yml)
</div>

---

## 왜 Sidecar Pivot인가?

| | Sidecar Pivot | macOS 기본 Sidecar |
|---|---|---|
| **세로로 세운 아이패드** | 화면이 똑바로 보인다 | 화면이 옆으로 누워 보인다 |
| **회전 방향** | 시계 방향과 반시계 방향 중에서 고른다 | 고를 수 없다 |
| **커서 속도** | 아이패드 화면에서만 따로 맞춘다 | 모든 화면이 같다 |
| **터치와 Apple Pencil** | 전달하지 않는다 | 쓸 수 있다 |
| **필요한 권한** | 화면 기록 | 없음 |
| **가격** | 무료, MIT 라이선스 | macOS에 포함 |

## 주요 기능

- **세로 가상 디스플레이**: Sidecar 화면의 가로와 세로를 맞바꾼 HiDPI 화면을 만든다. macOS는 이 화면을 외부 모니터처럼 다룬다.
- **회전 출력**: 세로 화면을 캡처하고 90도 돌려 아이패드에 그린다. 초당 최대 60번 다시 그린다.
- **회전 방향 선택**: 시계 방향 90도와 반시계 방향 90도 중에서 고른다. 아이패드를 어느 쪽으로 세워도 맞출 수 있다.
- **커서 속도 자동 맞춤**: 메인 화면과 아이패드의 포인트 밀도를 비교해 커서 이동 배율을 정한다. 설정 창의 슬라이더를 움직이면 자동이 꺼지고, 1배에서 4배 사이에서 직접 정한 배율을 쓴다.
- **커서 이탈 방지**: 원래의 가로 Sidecar 화면을 커서가 닿기 어려운 모서리로 옮긴다. 커서가 그 화면에 들어오면 가장 가까운 다른 화면으로 옮긴다.
- **이전 상태 복원**: 세로 모드를 켜 둔 채 종료하면 다음 실행에서 바로 켜진다.
- **권한 유지**: 모든 릴리스를 같은 인증서로 서명한다. 새 버전으로 바꿔도 화면 기록 권한을 다시 허용하지 않는다.
- **자동 업데이트**: 앱이 하루에 한 번 새 버전을 확인한다. 새 버전이 있으면 알리고, 설치를 고르면 내려받아 교체한 뒤 다시 실행한다. 자동 확인을 끄면 설정 창에서 직접 확인하고 설치한다.
- **메뉴바 메뉴**: 메뉴바 아이콘의 메뉴는 "설정…", "업데이트 확인…", "Sidecar Pivot 정보", "종료" 네 항목이다. 세로 모드, 회전 방향, 커서 속도는 설정 창에서 바꾼다. 정보 창은 버전, 빌드 번호, 개발자 연락처를 보인다.

## 알아 둘 점

- 앱은 터치와 Apple Pencil 입력을 세로 화면으로 전달하지 않는다.
- 앱은 비공개 API `CGVirtualDisplay`를 쓴다. macOS 업데이트 뒤에 동작하지 않을 수 있다. 동작을 확인한 버전은 macOS 27.2.1이다.
- 앱은 세로 모드를 켜기 전에 Sidecar 화면에 있던 창을 옮기지 않는다. 그 창은 가려진다.
- Sidecar 연결이 끊기면 세로 모드가 꺼진다. 다시 연결한 뒤 세로 모드를 직접 켠다.
- 화면을 캡처해 다시 그리는 방식이라 지연이 있다. 지연 시간은 측정하지 않았다.
- 앱은 Apple의 공증을 받지 않았다. DMG를 내려받아 설치한 앱은 처음 실행할 때 macOS가 열지 않는다. 여는 순서는 [처음 실행할 때](#처음-실행할-때)에 있다. 자동 업데이트로 설치한 버전은 이 절차를 거치지 않는다.
- 자동 업데이트는 GitHub 릴리스에 첨부된 피드 파일을 읽는다. 앱은 이때 시스템 정보를 보내지 않는다. 설정 창에서 자동 확인을 끌 수 있다.
- 1.2.0 이하 버전에는 자동 업데이트가 없다. 이 버전들은 DMG를 내려받아 직접 교체한다.
- 메뉴바가 좁은 화면에서는 macOS가 이 앱의 메뉴바 아이콘을 표시하지 않을 수 있다. 이때는 앱을 한 번 더 실행한다. 설정 창이 뜬다.

## 설치

1. **[최신 DMG를 내려받는다](https://github.com/tylee-yeonge/sidecar-pivot/releases/latest)** (macOS 14 이상, Apple Silicon).
2. DMG를 열고 **Sidecar Pivot**을 Applications 폴더로 끌어다 놓는다.
3. Applications 폴더에 옮긴 앱을 실행한다. 처음에는 macOS가 앱을 열지 않는다. [처음 실행할 때](#처음-실행할-때)의 순서로 연다.
4. 세로 모드를 처음 켤 때 **화면 기록** 권한을 허용하고 앱을 다시 실행한다.

설치한 뒤의 새 버전은 앱이 알린다. 메뉴의 "업데이트 확인…"으로 직접 확인할 수도 있다.

### 처음 실행할 때

macOS는 Apple의 공증을 받지 않은 앱을 처음 열 때 막는다. 이 앱은 공증을 받지 않았다.

macOS 15 이상에서는 제목이 "'SidecarPivot'을(를) 열지 않음"인 창이 뜬다. 창은 Apple이 이 앱에 악성 코드가 없음을 확인할 수 없다고 알린다. 앱이 손상됐다는 뜻이 아니다. macOS 14에서는 창의 글이 다르지만 여는 순서는 같다.

**경고**: 창에서 "완료"를 누른다. "휴지통으로 이동"은 앱을 지운다.

1. 창에서 "완료"를 누른다.
2. **시스템 설정 → 개인정보 보호 및 보안**을 연다.
3. 아래쪽 "보안" 구역에서 "그래도 열기"를 누른다.
4. Mac의 로그인 암호를 입력한다.

- 이 절차는 내려받은 앱마다 한 번만 한다.
- 앱은 Applications 폴더에 옮긴 사본으로 실행한다. DMG 창 안의 앱을 바로 실행하면 macOS가 앱을 읽기 전용 임시 위치에서 실행한다. 이때는 새 버전을 확인하거나 설치할 수 없다. 설정 창의 "최신 버전 확인"은 "Applications 폴더에서 실행하세요"를 보인다.
- "그래도 열기"는 macOS가 앱을 막은 뒤 약 1시간 동안 보인다. 보이지 않으면 앱을 다시 실행한 뒤 확인한다.
- 자동 업데이트로 설치한 새 버전은 이 절차를 거치지 않는다.
- 이 창을 없애려면 Apple Developer ID로 서명하고 공증을 받아야 한다. 이 프로젝트는 자체 서명 인증서를 쓴다.

## 사용법

1. 아이패드를 Sidecar로 연결한다.
2. 아이패드를 가로로 든 상태에서 회전 잠금을 켠다.
3. 앱을 실행한다. 메뉴바에 아이콘이 생긴다. 창은 뜨지 않는다.
4. 메뉴바 아이콘을 누르고 "설정…"을 고른다.
5. 설정 창에서 세로 모드 스위치를 켠다.
6. 아이패드를 세로로 세운다.

화면이 거꾸로 보이면 회전 방향을 바꾼다. 세로 모드를 켜 둔 채 종료했으면 다음 실행에서는 세로 모드가 바로 켜진다.

| 메뉴 항목 | 동작 |
|---|---|
| 설정… | 설정 창을 연다 |
| 업데이트 확인… | 새 버전을 지금 확인한다. 새 버전이 있으면 설치할지 묻는다 |
| Sidecar Pivot 정보 | 버전, 빌드 번호, 개발자 이메일, GitHub 주소를 보인다 |
| 종료 | 앱을 끝낸다. 화면 배치가 원래대로 돌아온다 |

| 설정 창 항목 | 동작 |
|---|---|
| 세로 모드 | 세로 모드를 켜고 끈다 |
| 회전 방향 | 화면을 시계 방향 90도 또는 반시계 방향 90도로 돌린다. 기본값은 시계 방향이다 |
| 커서 속도 | 세로 화면 위의 커서 이동 배율을 1배에서 4배까지 0.25 단위로 정한다. 슬라이더를 움직이면 자동이 꺼진다 |
| 자동 | 메인 화면과 아이패드의 포인트 밀도를 비교해 커서 이동 배율을 정한다. 기본값은 켜짐이다 |
| 실행할 때 이전 상태로 시작 | 마지막에 세로 모드를 켜 두었으면 실행하자마자 세로 모드를 켠다. 기본값은 켜짐이다 |
| 자동으로 업데이트 확인 | 하루에 한 번 새 버전을 확인한다. 기본값은 켜짐이다 |
| 최신 버전 확인 | 새 버전이 있는지 확인하고 결과를 버튼 옆에 보인다. 자동 확인이 꺼져 있을 때만 보인다 |
| 업데이트 시작 | 찾은 새 버전을 내려받아 설치하고 앱을 다시 실행한다. 자동 확인이 꺼져 있을 때만 보이고, 새 버전을 찾았을 때만 켜진다 |
| 종료 | 앱을 끝낸다. 화면 배치가 원래대로 돌아온다 |

- 설정 창을 닫아도 앱은 계속 실행된다.
- 실행 중인 앱을 한 번 더 실행하면 설정 창이 뜬다.
- 설정은 값을 바꾸는 즉시 저장된다.

## 동작 방식

가로로만 인쇄하는 프린터에 세로 문서를 옆으로 눕혀 인쇄하는 것과 같다. 나온 종이를 돌리면 문서가 똑바로 보인다. 프린터는 Sidecar 화면이고, 세로 문서는 세로 가상 디스플레이다.

```mermaid
flowchart LR
    A["세로 가상<br/>디스플레이"] -->|"화면 프레임"| B["캡처"]
    B -->|"프레임"| C["90도 회전"]
    C -->|"가로 픽셀"| D["Sidecar 화면의<br/>전체 화면 창"]
    D -->|"Sidecar"| E["세로로 세운<br/>아이패드"]
```

| 구성 요소 | 쓰는 API |
|---|---|
| 가상 디스플레이 | `CGVirtualDisplay` (비공개 API) |
| 캡처 | ScreenCaptureKit |
| 회전 | Core Animation |
| 화면 배치 | Quartz Display Services |
| 자동 업데이트 | [Sparkle](https://sparkle-project.org) |

앱은 Sidecar 화면을 가상 디스플레이의 모서리에만 닿는 자리로 옮긴다. 커서가 그 화면에 들어오면 가장 가까운 다른 화면으로 옮긴다. 설계 결정과 근거는 [구현 계획](docs/superpowers/plans/2027-01-01-portrait-mode.md)에 있다.

## 소스에서 빌드

macOS 14 이상과 Xcode Command Line Tools(Swift 6)가 필요하다. Xcode는 필요 없다. 첫 빌드에서 SwiftPM이 Sparkle 패키지를 GitHub에서 내려받는다.

```bash
swift test                      # 단위 테스트
scripts/create-signing-cert.sh  # 자체 서명 인증서를 만든다 (한 번만, 선택)
scripts/build-app.sh            # build/SidecarPivot.app 을 만든다
scripts/make-dmg.sh             # build/SidecarPivot-macOS-arm64.dmg 를 만든다
scripts/make-appcast.sh v1.3.0  # build/appcast.xml 을 만든다 (업데이트 서명 키 필요)
```

빌드 스크립트는 서명 인증서가 없으면 ad-hoc 서명한다. 이 경우 다시 빌드할 때마다 화면 기록 권한을 다시 허용해야 한다.

릴리스는 태그 `v<버전>`을 푸시하면 GitHub Actions가 만든다. 워크플로는 저장소 비밀값 `SIGNING_CERTIFICATE_P12_BASE64`와 `SIGNING_CERTIFICATE_PASSWORD`에 든 인증서로 앱을 서명한다. 비밀값 `SPARKLE_PRIVATE_KEY`에 든 키로 DMG를 서명해 업데이트 피드 `appcast.xml`을 만들고, DMG와 함께 릴리스에 첨부한다. 버전별 변경 사항은 [CHANGELOG.md](CHANGELOG.md)에 있다.

## 라이선스

MIT. [LICENSE](LICENSE)를 본다.
