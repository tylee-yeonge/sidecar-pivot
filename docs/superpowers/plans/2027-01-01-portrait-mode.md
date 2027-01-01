# Sidecar 세로 모드 Implementation Plan

> 작성일: 2027-01-01
> 대상: 신규 macOS 메뉴바 앱 `SidecarPivot` (SwiftPM 패키지, 타깃 4개)
> 사유: macOS 27.2.1은 Sidecar 화면의 회전을 지원하지 않는다. 세로 가상 디스플레이를 회전 출력하는 앱으로 우회한다.
> Spec: 없음. 설계 판단이 얇아 결정 근거를 §0 표에 직접 적는다.

> 체크박스(`- [ ]`)로 진행을 추적한다. 각 Task는 검증 Step과 커밋 Step으로 끝난다.

**Goal:** 아이패드를 세로로 세워도 맥 화면이 똑바로 보이게 한다. 가로로만 인쇄하는 프린터에 세로 문서를 옆으로 눕혀 인쇄하고, 나온 종이를 돌려서 읽는 것과 같다. Phase 1이 끝나면 설정 창에서 세로 모드를 켜고 끌 수 있다.

| 비유 | 실제 용어 |
|---|---|
| 가로로만 인쇄하는 프린터 | Sidecar 화면 |
| 세로 문서 | 세로 가상 디스플레이 |
| 옆으로 눕혀 인쇄 | 회전 출력 |
| 종이를 돌려서 읽는다 | 아이패드를 세로로 세운다 |

비유와 다른 점: 인쇄는 한 번 한다. 이 앱은 초당 최대 60번 화면을 다시 그린다.

**Architecture:** 앱은 Sidecar 화면의 가로와 세로를 맞바꾼 가상 디스플레이를 만든다. 앱은 그 화면을 캡처하고 90도 돌려 Sidecar 화면의 전체 화면 창에 그린다. Sidecar 화면은 커서가 들어가지 못하는 자리로 옮긴다.

```mermaid
flowchart LR
    A["세로 가상<br/>디스플레이"] -->|"화면 프레임"| B["캡처<br/>(ScreenCaptureKit)"]
    B -->|"IOSurface"| C["회전 레이어<br/>(90도)"]
    C -->|"가로 픽셀"| D["출력 창<br/>(Sidecar 화면)"]
    D -->|"AirPlay"| E["아이패드"]
```

**Tech Stack:** Swift 6.4.2 (언어 모드 5), SwiftPM, AppKit, ScreenCaptureKit, Core Animation, Swift Testing. Xcode 없이 Command Line Tools로 빌드한다.

**Note on verification:** 자동 테스트는 좌표 계산만 확인한다. 화면 생성, 배치, 창은 실행 후 디스플레이 목록과 창 목록으로 확인한다. 회전된 화면이 똑바로 보이는지와 커서의 체감은 사용자가 아이패드에서 확인한다.

이 문서의 좌표는 예시 구성의 값이다. 예시 구성에서 메인 화면은 (0, 0, 1920, 1080)이고 Sidecar 화면은 메인 화면의 오른쪽 (1920, 298, 1349, 1011)에 있다. 단위는 포인트다.

## 0. 확정된 결정

| # | 항목 | 결정 | 근거 |
|---|---|---|---|
| 1 | 가상 디스플레이 API | 비공개 클래스 `CGVirtualDisplay`를 쓴다 | 공개 대안인 DriverKit 확장은 Apple이 부여하는 entitlement가 필요하다. macOS 27.2.1 런타임에 클래스 4개가 있다 |
| 2 | Sidecar 직접 회전 | 쓰지 않는다 | `MPDisplay canChangeOrientation`이 Sidecar 화면에서 false를 돌려준다 |
| 3 | 모드 선언 | 포인트 크기(1011x1349)로 선언하고 `hiDPI = 1`을 준다 | 이렇게 선언하면 2022x2698 픽셀 모드가 잡힌다. 픽셀 크기로 선언하면 1배 모드(1011x1350)가 잡힌다 |
| 4 | 회전 렌더 | Core Animation 레이어를 90도 돌린다 | Command Line Tools에는 Metal 셰이더 컴파일러가 없다. IOSurface를 레이어 내용으로 넣으면 복사가 없다 |
| 5 | 화면 배치 | 세로 화면을 Sidecar 화면 자리에 둔다. 완충 화면은 세로 화면의 바깥쪽 모서리에만 닿게 둔다. Sidecar 화면은 완충 화면의 바깥쪽 모서리에만 닿게 둔다 | macOS는 떨어져 있는 화면을 다른 화면에 붙인다. 모서리 한 점에서 닿는 배치는 그대로 받아들인다 |
| 6 | 배치 적용 범위 | `CGCompleteDisplayConfiguration`에 `.forAppOnly`를 준다 | 앱이 끝나면 Sidecar 화면이 원래 좌표로 돌아온다. 앱이 비정상 종료해도 같다 |
| 7 | 배치 확인 | 배치를 요청한 뒤 실제 좌표를 읽는다. 요청과 다르면 최대 10번 다시 요청한다 | 가상 디스플레이가 생긴 직후에는 macOS가 자체 배치로 요청을 덮어쓴다. 한 번만 요청하면 두 번째로 켤 때 세로 화면이 메인 화면의 왼쪽에 남는다 |
| 8 | 커서 이탈 방지 | 완충 화면이나 Sidecar 화면에 커서가 들어오면 가장 가까운 다른 화면으로 옮긴다. 두 화면을 덮은 창의 추적 영역으로 진입을 안다 | 추적 영역(`NSTrackingArea`)은 손쉬운 사용 권한이 필요 없다. 커서를 되돌리는 데 1-4밀리초가 걸린다 |
| 9 | Sidecar 판별 | 제조사 번호 `0x6161706C`과 모델 번호 `0x69506164`로 찾는다 | 화면 이름은 시스템 언어에 따라 바뀐다 |
| 10 | 빌드와 서명 | SwiftPM으로 빌드하고 스크립트로 `.app`을 조립한다. 자체 서명 인증서가 있으면 그 인증서로 서명한다. 없으면 ad-hoc 서명한다 | Xcode 없이 빌드된다. 자체 서명 인증서는 Apple 개발자 계정이 필요 없다. 이 인증서로 서명하면 요구 조건이 번들 식별자와 인증서로 정해져 빌드마다 같다. ad-hoc 서명의 요구 조건은 코드 해시라서 빌드마다 바뀐다 |
| 11 | 코드 스타일 | Swift 관례(lowerCamelCase, 같은 줄 중괄호)를 쓴다. 주석은 한국어로 쓴다 | AppKit 프로토콜 메서드가 camelCase라 다른 규칙과 섞이면 이름이 두 가지가 된다 |
| 12 | 조작 경로 | 메뉴바 아이콘의 메뉴는 창을 여는 항목과 종료만 담는다. "설정…"은 설정 창을 열고 "Sidecar Pivot 정보"는 정보 창을 연다. 세로 모드, 회전 방향, 커서 속도는 설정 창에서만 바꾼다. 앱은 실행할 때 창을 띄우지 않는다. 실행 중인 앱을 다시 실행하면 설정 창이 커서가 있는 화면에 뜬다 | 같은 조작을 메뉴와 설정 창 두 곳에 두지 않는다. 메뉴바 앱은 실행할 때 창을 띄우지 않는 것이 관례다. 메뉴바가 좁은 화면에서는 macOS가 메뉴바 아이콘을 화면 밖 좌표에 둔다. 세로 화면의 메뉴바는 폭이 1011포인트다. 다시 실행하는 경로는 그런 화면에서 설정 창을 여는 수단이다 |
| 13 | 회전 방향 | 시계 방향 90도와 반시계 방향 90도 중에서 고른다. 기본값은 시계 방향이다 | 아이패드를 세우는 방향은 거치 방식에 따라 다르다 |
| 14 | 커서 속도 보정 | 커서 위치를 1/120초마다 읽는다. 세로 화면 안에서 움직였으면 그 거리의 (배율 - 1)배만큼 커서를 더 보낸다 | macOS는 모든 화면에서 커서를 같은 포인트 수만큼 움직인다. 아이패드는 같은 길이 안에 포인트가 더 촘촘해서 커서가 느리게 보인다. 위치를 읽고 쓰는 방식은 권한이 필요 없다 |
| 15 | 이전 상태 복원 | 사용자가 설정 창의 스위치로 켜고 끈 결과만 저장한다. 실행할 때 마지막 상태가 켜짐이면 세로 모드를 켠다. 설정 창의 체크박스로 끌 수 있고 기본값은 켜짐이다 | Sidecar 연결이 끊겨 저절로 꺼진 경우까지 저장하면 다음 실행에서 꺼진 채로 시작한다. 실행하자마자 화면 배치가 바뀌는 동작이라 끌 수단을 둔다 |
| 16 | 커서 좌표 | 보정은 정수 좌표로만 커서를 옮긴다. 버린 소수 부분은 다음 이동에 더한다 | macOS는 프로그램이 옮긴 커서를 정수 좌표에 놓는다. (2220.3, 598.7)로 옮기면 (2220, 598)에 놓인다. 소수점 좌표로 옮기면 그 차이가 사용자의 이동으로 잡혀 커서가 저절로 흘러간다 |
| 17 | 커서 속도 자동 맞춤 | 이동 배율을 (아이패드의 포인트 밀도) / (메인 화면의 포인트 밀도)로 계산한다. 아이패드의 밀도는 264ppi 패널과 2배 배율에서 나온 상수 5.197포인트/mm를 쓴다. 메인 화면이 미러링 묶음이면 가장 촘촘한 화면을 기준으로 삼는다 | Sidecar 화면이 보고하는 물리 크기는 실제 패널보다 약 17% 크다. 미러링 묶음에서는 물리 크기가 가장 작은 화면이 실제로 보는 화면일 가능성이 높다 |
| 18 | 배포 | GitHub Actions가 DMG를 만들어 GitHub 릴리스에 첨부한다. 태그 푸시, 릴리스 게시, 수동 실행에 반응한다. 대상은 Apple Silicon이다. DMG 파일 이름은 `SidecarPivot-macOS-arm64.dmg`로 고정한다. 실행기는 저장소 비밀값에 든 자체 서명 인증서로 서명한다. 비밀값이 없으면 릴리스를 만들지 않는다 | 공개 저장소는 GitHub Actions를 무료로 쓴다. 파일 이름이 고정이면 최신 버전의 내려받기 주소가 바뀌지 않는다. 같은 인증서로 서명한 릴리스끼리는 화면 기록 권한이 유지된다. ad-hoc 서명은 버전마다 권한을 다시 허용해야 해서 비채택. Apple Developer ID와 공증은 연 99달러가 들어 비채택 |
| 19 | 커서 이동 뒤의 입력 멈춤 | 보정을 준비할 때 이벤트 소스의 입력 억제 시간을 0으로 맞춘다 | macOS는 프로그램이 커서를 옮기면 그 뒤 0.25초 동안 마우스 입력을 무시한다. 이 멈춤이 남으면 커서가 한 번 움직일 때마다 250밀리초씩 선다. `CGAssociateMouseAndMouseCursorPosition`은 앱이 맨 앞에 나와 있을 때만 이 멈춤을 없앤다 |
| 20 | 앱 아이콘 | 원본 그림은 스크립트로 그리고 1024픽셀 PNG 하나를 저장소에 둔다. 크기별 그림과 icns 파일은 빌드할 때 만든다 | 그림을 고칠 때 스크립트만 고치면 된다. 저장소에 크기별 파일 10개를 두지 않는다 |
| 21 | 정보 창 | macOS의 표준 정보 창을 쓴다. 버전과 빌드 번호는 번들의 `Info.plist`에서 읽는다. 개발자 이름, 이메일, 저장소 주소는 `AboutPanel`의 상수다 | 표준 정보 창은 아이콘, 이름, 버전, 저작권을 스스로 배치한다. 창을 따로 만들지 않는다 |
| 22 | 빌드 번호 | 빌드 스크립트가 커밋 수(`git rev-list --count HEAD`)를 번들의 `CFBundleVersion`에 넣는다. 저장소의 `Info.plist`에는 자리값 1을 둔다. 릴리스 워크플로는 전체 커밋 기록을 받는다 | 커밋 수는 커밋할 때마다 늘어서 빌드를 구분한다. 손으로 올리는 값은 빠뜨리기 쉽다. 워크플로의 기본 체크아웃은 커밋 하나만 받아서 커밋 수가 1이 된다 |
| 23 | 자동 업데이트 | Sparkle 2 프레임워크를 쓴다. 업데이트 파일은 Sparkle의 EdDSA 키로 서명한다 | Sparkle은 Apple의 공증 없이 EdDSA 서명으로 업데이트 파일을 검증한다. 내려받기, 서명 검증, 교체, 재실행을 직접 구현하면 검증 실수가 보안 사고가 된다. 새 버전을 알리기만 하는 방식은 설치가 수동이라 비채택 |
| 24 | 업데이트 피드 | 릴리스마다 `appcast.xml`을 DMG와 함께 첨부한다. 앱은 `releases/latest/download/appcast.xml`을 읽는다. 피드는 최신 버전 하나만 담는다 | 주소가 고정이라 피드를 따로 올려 둘 곳이 필요 없다. 이전 버전은 모두 최신 DMG 전체를 받아 교체한다 |
| 25 | 업데이트 확인 | 자동 확인을 기본으로 켠다(`SUEnableAutomaticChecks`). 주기는 Sparkle의 기본값인 하루다. 설정 창의 체크박스로 끌 수 있다 | 기본값을 정하지 않으면 Sparkle이 두 번째 실행에서 허락을 묻는 창을 띄운다. 메뉴바 앱에서는 그 창이 다른 창 뒤에 묻힌다 |
| 26 | 새 버전 알림 | 예약된 확인에서 새 버전을 찾으면 Sparkle이 창을 맨 앞에 띄울 수 있을 때만 창을 띄운다. 그렇지 않으면 메뉴의 "업데이트 확인…" 항목의 제목을 새 버전 이름으로 바꾼다 | 이 앱은 Dock 아이콘이 없다. 다른 앱의 창 뒤에 뜬 창은 다시 찾기 어렵다 |
| 27 | Sparkle 프레임워크 묶기 | 빌드 스크립트가 프레임워크를 `Contents/Frameworks`에 복사한다. XPC 서비스, 헤더, 모듈 정의는 뺀다. 프레임워크는 ad-hoc으로 다시 서명하고, 인증서는 앱 번들에만 쓴다 | Xcode가 없어서 프레임워크를 넣고 서명하는 단계를 스크립트가 한다. XPC 서비스는 샌드박스를 쓰는 앱에만 필요하다. 앱 번들의 서명이 프레임워크의 해시를 포함한다. 키체인의 키를 쓰는 서명이 여러 번이면 키 사용을 묻는 창도 그만큼 뜬다. Sparkle은 EdDSA 서명이 맞으면 코드 서명의 종류를 따지지 않는다 |
| 28 | 직접 확인과 설치 | 자동 확인이 꺼져 있으면 설정 창에 "최신 버전 확인" 버튼, 확인 결과, "업데이트 시작" 버튼을 보인다. 확인은 설치를 제안하지 않는 `checkForUpdateInformation`으로 한다. 설치는 Sparkle 표준 화면의 하위 클래스가 묻는 창을 건너뛰게 해서 시작한다. 확인 결과는 확인이 끝난 뒤에 화면에 반영한다 | 자동 확인을 끈 사용자에게는 새 버전을 알 방법이 따로 필요하다. "업데이트 시작"을 누른 사용자는 이미 설치를 고른 것이라 다시 묻지 않는다. 내려받기 진행 창과 오류 창은 Sparkle의 것을 그대로 쓴다. Sparkle은 진행 중인 확인이 끝나기 전에는 설치 요청을 받지 않는다 |
| 29 | 완충 화면 | 세로 화면과 Sidecar 화면 사이에 800x600포인트 가상 디스플레이를 하나 둔다. 이 화면은 어디에도 출력하지 않는다 | macOS는 모서리만 닿은 화면 사이에서도 커서를 대각선으로 넘긴다. 세로 화면의 구석으로 민 커서는 완충 화면에 들어가고, 완충 화면은 보이지 않는다. 한 번의 마우스 이동은 이 크기를 넘지 못하므로 커서가 완충 화면을 건너뛰지 못한다. macOS 27.2.1은 가로 800포인트, 세로 600포인트보다 작은 가상 디스플레이를 활성화하지 않는다. 800x600은 활성화되는 가장 작은 크기다. macOS에는 특정 화면에 커서가 들어가지 못하게 하는 기능이 없다. 입력을 가로채는 방식은 손쉬운 사용 권한이 필요하고 커서가 넘어간 뒤에야 알 수 있어 비채택 |
| 30 | 배치 재적용 | 화면 구성이 바뀌면 완충 화면과 Sidecar 화면의 자리를 세로 화면의 현재 자리 기준으로 다시 계산한다. 실제 좌표가 다르면 배치를 다시 적용한다. 30초 안에 5번을 넘기면 다시 적용하지 않는다 | 시스템 설정에서 배치를 바꾸면 Sidecar 화면이 세로 화면과 변을 맞댈 수 있다. 세로 화면의 자리는 사용자가 정한 대로 둔다. macOS가 배치를 계속 되돌리는 경우에 화면이 반복해서 깜빡이지 않게 횟수를 제한한다 |
| 31 | 커서 높이 보정 | 커서가 메인 화면과 세로 화면의 경계를 넘으면, 넘기 전의 높이를 mm로 환산해 건너편 화면의 같은 높이로 옮긴다. 건너편 화면이 실제로 없는 높이에서 넘으면 가장 가까운 끝으로 옮긴다. 두 화면이 좌우로 나란할 때만 동작한다 | macOS는 화면을 포인트 수로 이어 붙인다. 아이패드는 1mm에 5.20포인트, 이 프로젝트를 만든 기기의 모니터는 2.74포인트라 경계를 넘을 때 높이가 어긋난다. 배치의 높이만 옮기면 한 지점에서만 맞는다. 해상도를 바꿔 밀도를 맞추면 아이패드의 작업 공간이 533x711포인트로 줄어 비채택 |
| 32 | 닿지 않은 변의 처리 | 커서가 화면의 변에 막혀 있는데 건너편 화면 쪽으로 미는 움직임이 오면, 그 높이에 건너편 화면이 실제로 있을 때 커서를 건너편으로 옮긴다. 마우스 이동량은 전역 이벤트 모니터로 받는다 | 세로 화면은 1349포인트이고 메인 화면은 1080포인트라, 세로 화면의 변 가운데 일부는 macOS의 배치에서 메인 화면과 닿지 않는다. 전역 이벤트 모니터는 마우스 이동에 대해 손쉬운 사용 권한을 요구하지 않는다. 커서가 막혀 있을 때도 이동량이 온다 |
| 33 | 아이패드의 위치 설정 | 두 화면에 같은 번호의 가로선을 두 개씩 띄운다. 세로 화면의 선은 높이의 25%와 75% 자리에 고정한다. 사용자가 메인 화면의 선을 끌어 세로 화면의 선과 일직선으로 맞춘다. 앱은 두 쌍의 높이에서 아이패드의 위치와 메인 화면의 실제 높이를 계산해 저장한다. 맞춘 적이 없으면 두 화면의 아래쪽 끝을 맞춘 값과 macOS가 보고하는 크기를 쓴다 | 아이패드가 모니터 옆 어느 높이에 놓였는지는 앱이 알 수 없다. 거리를 mm로 정하는 슬라이더는 자로 재야 해서 비채택. macOS가 보고하는 메인 화면의 폭은 이 프로젝트를 만든 기기에서 14mm 다르게 읽힐 때가 있었다. 선 두 쌍으로 맞추면 이 값에 의존하지 않는다 |
| 34 | 앱 아이콘의 출처 | 앱이 시작할 때 번들의 icns 파일을 읽어 앱 아이콘 이름(`NSImage.applicationIconName`)으로 등록한다. 아이콘을 처음 읽기 전에 등록한다 | Sparkle의 업데이트 창은 이 이름으로 아이콘을 읽는다. macOS 27은 이 이름의 그림을 그릴 때마다 아이콘 서비스에 요청하고, 서비스가 그림을 만드는 동안에는 기본 아이콘을 그린다. 등록한 그림은 파일에서 읽은 비트맵이라 서비스를 거치지 않는다. 한 번 읽은 뒤에는 시스템의 그림이 그 이름을 차지해서 등록이 거부된다 |

## 0.1 이 계획이 보장하지 않는 것

- macOS 업데이트 뒤에도 `CGVirtualDisplay`가 동작한다는 보장은 없다.
- 지연을 측정하지 않았다. 쓸 만한 수준인지는 사용자가 판단한다.
- Phase 1은 아이패드의 터치와 펜슬 입력을 세로 화면으로 전달하지 않는다.
- 서명 인증서가 없는 환경에서는 ad-hoc 서명한다. 이때는 다시 빌드하면 화면 기록 권한을 다시 허용해야 한다.
- 자체 서명 인증서로 서명할 때 macOS가 키 사용을 묻는 창을 띄울 수 있다. 빌드는 그 결정을 기다린다.
- 앱은 세로 모드를 켜기 전에 Sidecar 화면에 있던 창을 옮기지 않는다. 그 창은 출력 창 뒤에 남는다.
- 활성 디스플레이가 3개 이상이면 모서리 배치가 다른 화면과 겹칠 수 있다. 이때는 macOS가 좌표를 고친다.
- DRM 영상은 캡처되지 않을 수 있다. 확인하지 못했다.
- 커서 속도 보정은 펜 태블릿처럼 절대 좌표를 쓰는 장치에서 확인하지 못했다.
- 커서 속도 자동 맞춤은 화면이 보고하는 물리 크기를 믿는다. 크기를 잘못 보고하는 화면에서는 배율이 맞지 않는다. iPad mini는 패널 밀도가 달라 배율이 약 19% 작게 나온다.
- GitHub 릴리스의 DMG는 Apple의 공증을 받지 않았다. 내려받은 앱은 새 버전마다 macOS가 처음 실행을 막는다.
- 서명 인증서의 개인 키가 유출되면 무효로 만들 수단이 없다. 그 키로 서명한 프로그램은 사용자의 Mac에서 화면 기록 권한을 이어받는다.
- 다른 사람의 Mac에서 새 버전으로 바꿨을 때 권한이 유지되는지는 확인하지 못했다.

## Global Constraints

- 비공개 API는 `CGVirtualDisplay` 계열만 쓴다.
- 손쉬운 사용 권한을 쓰지 않는다.
- 앱은 Sidecar 연결과 해제를 하지 않는다. 사용자가 연결한다.
- 미러링 설정을 바꾸지 않는다. 활성 디스플레이 목록만 다룬다.
- 커밋과 푸시는 사용자가 요청할 때만 한다.
- 문서에 개인 환경의 장치 이름을 적지 않는다.

---

## Phase 1: 세로 출력 (1.0.0)

### Task 1-1: 패키지 골격과 비공개 API 헤더

**Files:**
- Create: `Package.swift`
- Create: `.gitignore`
- Create: `Sources/CGVirtualDisplayPrivate/include/CGVirtualDisplayPrivate.h`
- Create: `Sources/CGVirtualDisplayPrivate/CGVirtualDisplayPrivate.m`

**Interfaces:** 모듈 `CGVirtualDisplayPrivate`. 클래스 `CGVirtualDisplay`, `CGVirtualDisplayDescriptor`, `CGVirtualDisplaySettings`, `CGVirtualDisplayMode`.

- [x] **Step 1: `Package.swift`를 쓴다**

타깃은 `CGVirtualDisplayPrivate`(Objective-C 헤더), `PivotCore`(좌표 계산), `SidecarPivot`(실행 파일), `PivotCoreTests`다. 플랫폼은 macOS 14 이상이다.

- [x] **Step 2: 헤더를 쓴다**

런타임에서 읽은 시그니처를 그대로 선언한다. `width`, `height`, `hiDPI`, `maxPixelsWide`, `maxPixelsHigh`, `vendorID`, `productID`, `serialNum`은 `unsigned int`다. `refreshRate`는 `double`이다.

- [x] **Step 3: 검증 — Task 1-6에서 패키지 전체를 빌드한다**

이 Task의 커밋만으로는 빌드되지 않는다. `Package.swift`가 선언한 나머지 타깃의 소스가 Task 1-2부터 Task 1-6까지 차례로 들어온다.

- [x] **Step 4: Commit**

```bash
git add Package.swift .gitignore Sources/CGVirtualDisplayPrivate
git commit -m "chore: add package skeleton and private display header"
```

---

### Task 1-2: 좌표 계산 로직

**Files:**
- Create: `Sources/PivotCore/PivotGeometry.swift`
- Create: `Tests/PivotCoreTests/PivotGeometryTests.swift`

**Interfaces:**
- `SidecarIdentity.matches(vendor:model:) -> Bool`
- `PivotGeometry.portraitSize(of:) -> CGSize`
- `PivotGeometry.layout(sidecar:main:) -> PivotLayout` (`virtualOrigin`, `sidecarOrigin`)
- `PivotGeometry.nearestPoint(to:in:) -> CGPoint?`
- `PivotGeometry.cocoaFrame(for:primaryHeight:) -> CGRect`

- [x] **Step 1: 실패하는 테스트를 쓴다**

| 테스트 | 입력 | 기대 결과 |
|---|---|---|
| 오른쪽 배치 | Sidecar가 메인의 오른쪽 | 세로 화면 (1920, 298), Sidecar (2931, 1647) |
| 왼쪽 배치 | Sidecar (-1349, 0) | 세로 화면 (-1011, 0), Sidecar (-2360, 1349) |
| 위쪽 배치 | Sidecar (0, -1011) | 세로 화면 (0, -1349), Sidecar (1011, -2360) |
| 아래쪽 배치 | Sidecar (0, 1080) | 세로 화면 (0, 1080), Sidecar (1011, 2429) |
| 커서 밀어내기 | 점 (2931, 1647), 화면 2개 | (2930, 1646) |
| Cocoa 좌표 변환 | (2931, 1647, 1349, 1011), 높이 1080 | (2931, -1578, 1349, 1011) |

- [x] **Step 2: 실패를 확인한다**

```bash
swift test
```

기대 출력: `PivotCore`의 소스가 없어 패키지 로드가 실패한다.

- [x] **Step 3: `PivotGeometry.swift`를 쓴다**

배치 규칙은 다음과 같다. Sidecar 화면이 메인 화면의 왼쪽에 있으면 세로 화면의 오른쪽 변을 Sidecar 화면의 오른쪽 변에 맞춘다. 그 밖에는 왼쪽 변을 맞춘다. Sidecar 화면이 메인 화면의 위에 있으면 아래 변을 맞춘다. 그 밖에는 위 변을 맞춘다. Sidecar 화면은 세로 화면에서 메인 화면의 반대쪽 모서리에 둔다.

- [x] **Step 4: 검증 — 테스트를 통과시킨다**

```bash
swift test
```

기대 출력: 모든 테스트가 통과한다. 첫 실행이 `TestingMacros` 플러그인 오류로 실패하면 같은 명령을 다시 실행한다.

- [x] **Step 5: Commit**

```bash
git add Sources/PivotCore Tests/PivotCoreTests
git commit -m "feat: add display layout geometry"
```

---

### Task 1-3: 가상 디스플레이와 배치 적용

**Files:**
- Create: `Sources/SidecarPivot/VirtualDisplay.swift`
- Create: `Sources/SidecarPivot/DisplayControl.swift`

**Interfaces:**
- `VirtualDisplay(pointSize:sizeInMillimeters:)`, `displayID`, `pixelSize`
- `DisplayControl.activeDisplays()`, `sidecarDisplay()`, `setOrigins(_:)`, `waitUntil(timeout:_:)`

- [x] **Step 1: `VirtualDisplay.swift`를 쓴다**

`autoreleasepool` 안에서 만든다. 풀 밖에서 만들면 참조를 놓아도 화면이 남는다. 식별 번호는 제조사 `0x5350`, 제품 `0x5056`, 일련번호 1이다. 물리 크기는 Sidecar 화면의 `CGDisplayScreenSize`를 맞바꾼 값이다.

- [x] **Step 2: `DisplayControl.swift`를 쓴다**

`setOrigins`는 한 번의 설정 트랜잭션으로 여러 화면의 원점을 바꾼다. 적용 범위는 `.forAppOnly`다.

- [x] **Step 3: 검증 — Task 1-6의 실행 검증에서 함께 확인한다**

진행 상황 (2027-01-01): 세로 화면이 (1920, 298, 1011, 1349)에 2022x2698 픽셀로 생긴다.

- [x] **Step 4: Commit**

```bash
git add Sources/SidecarPivot/VirtualDisplay.swift Sources/SidecarPivot/DisplayControl.swift
git commit -m "feat: create portrait virtual display and arrange displays"
```

---

### Task 1-4: 캡처와 회전 출력 창

**Files:**
- Create: `Sources/SidecarPivot/ScreenCapture.swift`
- Create: `Sources/SidecarPivot/ViewerWindow.swift`

**Interfaces:**
- `ScreenCapture.start(displayID:pixelSize:)`, `stop()`, `onFrame`, `onStopped`
- `ViewerWindow(frame:angle:)`, `show(_:)`, `fit(to:)`, `setAngle(_:)`, `onCursorEntered`

- [x] **Step 1: `ScreenCapture.swift`를 쓴다**

스트림 설정은 픽셀 크기 2022x2698, 최소 프레임 간격 1/60초, 픽셀 형식 BGRA, 커서 표시, 큐 깊이 3이다. 상태가 `complete`인 프레임만 넘긴다. 프레임은 메인 큐에서 넘긴다.

- [x] **Step 2: `ViewerWindow.swift`를 쓴다**

창은 테두리가 없다. 창 레벨은 `.screenSaver`다. 창은 key 창이 되지 않는다. 내용 레이어의 크기는 뷰의 가로와 세로를 맞바꾼 값이다. 레이어는 뷰 중앙에서 90도 회전한다. 출력 뷰는 추적 영역으로 커서 진입을 알린다. 추적 영역의 옵션은 `.mouseEnteredAndExited`, `.mouseMoved`, `.activeAlways`, `.inVisibleRect`다.

- [x] **Step 3: 검증 — Task 1-6의 실행 검증에서 함께 확인한다**

진행 상황 (2027-01-01): 출력 창은 (2931, 1647, 1349, 1011)에 레벨 1000으로 뜬다. 화면 기록 권한을 허용하면 캡처가 오류 없이 시작된다. 아이패드에 세로 화면이 보인다. 사용자가 확인했다.

- [x] **Step 4: Commit**

```bash
git add Sources/SidecarPivot/ScreenCapture.swift Sources/SidecarPivot/ViewerWindow.swift
git commit -m "feat: capture virtual display and render rotated output"
```

---

### Task 1-5: 세션과 커서 이탈 방지

**Files:**
- Create: `Sources/SidecarPivot/PivotSession.swift`

**Interfaces:** `PivotSession.start(direction:cursorGain:captureEnabled:)`, `stop()`, `setDirection(_:)`, `setCursorGain(_:)`, `isRunning`, `onStopped`

- [x] **Step 1: `PivotSession.swift`를 쓴다**

시작 순서는 권한 확인, Sidecar 화면 찾기, 가상 디스플레이 생성, 배치 적용, 출력 창 표시, 캡처 시작이다. 배치 적용은 실제 좌표가 요청과 같아질 때까지 0.5초 간격으로 최대 10번 요청한다. 커서가 출력 창에 들어오면 `PivotGeometry.nearestPoint`가 돌려준 점으로 커서를 옮긴다. 끝낼 때는 가상 디스플레이가 사라진 뒤 Sidecar 화면의 원점을 되돌린다. Sidecar 화면이 사라지면 세션을 끝낸다.

- [ ] **Step 2: 검증 — Task 1-6의 실행 검증에서 함께 확인한다**

진행 상황 (2027-01-01): 시작과 종료를 세 번 반복했다. 매번 배치가 요청 좌표와 같고, 끄면 Sidecar 화면이 원래 좌표로 돌아온다. 커서를 밀어내는 동작은 실제 마우스 이동이 필요해 실행하지 못했다. 잔여 확인은 V5다.

- [x] **Step 3: Commit**

```bash
git add Sources/SidecarPivot/PivotSession.swift
git commit -m "feat: keep cursor out of the parked sidecar display"
```

---

### Task 1-6: 메뉴바 항목과 앱 번들

**Files:**
- Create: `Sources/SidecarPivot/main.swift`
- Create: `Sources/SidecarPivot/AppDelegate.swift`
- Create: `Resources/Info.plist`
- Create: `scripts/build-app.sh`

**Interfaces:** 실행 인자 `--enable`(실행 직후 세로 모드를 켠다), `--no-capture`(캡처와 권한 확인을 건너뛴다. 진단용이다).

- [x] **Step 1: 메뉴바 항목을 쓴다**

앱은 메뉴바에 아이콘을 둔다. 아이콘의 메뉴는 "종료"를 담는다. 창을 여는 항목은 Task 2-8이 넣는다.

- [x] **Step 2: `Info.plist`와 빌드 스크립트를 쓴다**

번들 식별자는 `io.github.tylee-yeonge.sidecar-pivot`이다. `LSUIElement`는 true다.

- [x] **Step 3: 검증 — 캡처 없이 실행한다**

```bash
scripts/build-app.sh
build/SidecarPivot.app/Contents/MacOS/SidecarPivot --enable --no-capture
```

기대 결과: 세로 화면이 (1920, 298, 1011, 1349)에 생긴다. Sidecar 화면이 (2931, 1647)로 옮겨진다. 출력 창이 Sidecar 화면 전체를 덮는다. 앱을 끝내면 Sidecar 화면이 (1920, 298)로 돌아온다.

진행 상황 (2027-01-01): 기대 결과와 같다.

- [x] **Step 4: Commit**

```bash
git add Sources/SidecarPivot/main.swift Sources/SidecarPivot/AppDelegate.swift Resources scripts
git commit -m "feat: add menu bar toggle and app bundle script"
```

---

### Task 1-7: 회전 방향 설정

**Files:**
- Modify: `Sources/PivotCore/PivotGeometry.swift`
- Modify: `Tests/PivotCoreTests/PivotGeometryTests.swift`
- Modify: `Sources/SidecarPivot/PivotSession.swift`
- Modify: `Sources/SidecarPivot/AppDelegate.swift`

**Interfaces:** `RotationDirection`(`clockwise`, `counterclockwise`), `PivotGeometry.rotationAngle(for:) -> CGFloat`. 설정은 `UserDefaults` 키 `rotationDirection`에 원시값 문자열로 저장한다.

- [x] **Step 1: 실패하는 테스트를 쓴다**

시계 방향의 각도는 -π/2다. 반시계 방향의 각도는 π/2다. 모르는 원시값은 nil이 된다.

- [x] **Step 2: 회전 방향을 구현한다**

시계 방향은 화면을 시계 방향으로 90도 돌려 그린다. 이때 아이패드는 반시계 방향으로 돌려 세운다. 실행 중에 방향을 바꾸면 출력 창에 곧바로 반영한다.

- [ ] **Step 3: 검증 — 테스트를 통과시킨다**

진행 상황 (2027-01-01): 테스트가 통과한다. 두 방향이 아이패드에서 바르게 보이는지는 확인하지 못했다. 잔여 확인은 V8이다.

- [x] **Step 4: Commit**

```bash
git commit -m "feat: add rotation direction setting"
```

---

### Task 1-8: 설정 창

**Files:**
- Create: `Sources/SidecarPivot/SettingsPanel.swift`
- Modify: `Sources/SidecarPivot/AppDelegate.swift`

**Interfaces:** `SettingsPanel.show()`, `update(isRunning:isBusy:direction:cursorGain:)`, `onTogglePivot`, `onSelectDirection`, `onChangeCursorGain`

- [x] **Step 1: `SettingsPanel.swift`를 쓴다**

창은 세로 모드 스위치, 회전 방향 선택, 커서 속도 슬라이더, 종료 버튼을 담는다. 창 제목은 `Sidecar Pivot 설정`이다. 창은 커서가 있는 화면의 가운데에 뜬다. 창을 닫아도 앱은 끝나지 않는다.

- [x] **Step 2: 재실행에 창을 연결한다**

실행 중인 앱을 다시 실행하면(`applicationShouldHandleReopen`) 창을 띄운다. 메뉴에서 창을 여는 경로는 Task 2-8이 만든다.

- [ ] **Step 3: 검증 — 창이 뜨는지 확인한다**

실행 중인 앱을 다시 실행한다.

```bash
open build/SidecarPivot.app
```

진행 상황 (2027-01-01): 다시 실행하면 창 목록에 설정 창이 나오고 로그에 `settings shown on reopen`이 남는다. 창의 컨트롤로 세로 모드를 켜고 끄는 동작은 확인하지 못했다. 잔여 확인은 V7이다.

- [x] **Step 4: Commit**

```bash
git commit -m "feat: show control window on launch instead of cursor menu"
```

---

### Task 1-9: 커서 속도 보정

**Files:**
- Create: `Sources/PivotCore/CursorGain.swift`
- Create: `Tests/PivotCoreTests/CursorGainTests.swift`
- Create: `Sources/SidecarPivot/CursorBooster.swift`
- Modify: `Sources/SidecarPivot/PivotSession.swift`
- Modify: `Sources/SidecarPivot/AppDelegate.swift`
- Modify: `Sources/SidecarPivot/SettingsPanel.swift`

**Interfaces:**
- `PivotGeometry.boostedPoint(previous:current:gain:virtual:others:) -> CGPoint?`
- `CursorBooster.start(virtualID:sidecarID:gain:)`, `stop()`, `setGain(_:)`
- 설정은 `UserDefaults` 키 `cursorGain`에 저장한다. 범위는 1배에서 4배까지 0.25 단위이고 기본값은 1배다.

- [x] **Step 1: 실패하는 테스트를 쓴다**

| 테스트 | 입력 | 기대 결과 |
|---|---|---|
| 배율 1 | 세로 화면 안에서 10포인트 이동, 배율 1 | nil |
| 이동 없음 | 같은 위치, 배율 2 | nil |
| 화면 진입 | 직전 위치가 메인 화면, 배율 2 | nil |
| 순간 이동 | 600포인트 이동, 배율 2 | nil |
| 안쪽 이동 | (2390, 904)에서 (2400, 900), 배율 2.5 | (2415, 894) |
| 옆 화면으로 | (1935, 600)에서 (1925, 600), 배율 2 | (1915, 600) |
| 끝에서 멈춤 | (2915, 1630)에서 (2925, 1640), 배율 3 | (2930, 1646) |

- [x] **Step 2: 계산과 보정을 구현한다**

`CursorBooster`는 전용 큐에서 1/120초마다 커서 위치를 읽는다. 직전 위치와 현재 위치가 모두 세로 화면 안이면 커서를 더 보낸다. 옮길 위치는 `CursorBoost`가 정한다(Task 2-3). 배율이 1이면 타이머를 돌리지 않는다. 한 번에 300포인트보다 멀리 움직인 경우는 보정하지 않는다.

- [x] **Step 3: 검증 — 이동 거리를 비교한다**

진행 상황 (2027-01-01): 세로 화면 안에서 커서를 5포인트씩 10번 옮기는 프로그램으로 확인했다. 이동 거리는 보정 없이 50포인트, 2배에서 100포인트, 3배에서 150포인트다. 실제 마우스에서 커서가 끊기지 않고 움직이는 것은 Task 2-3의 수정이 들어간 빌드에서 사용자가 확인했다.

- [x] **Step 4: Commit**

```bash
git commit -m "feat: add cursor speed gain for the portrait display"
```

---

### Task 1-10: 릴리스 1.0.0

**Files:**
- Create: `CHANGELOG.md`
- Modify: `Resources/Info.plist` (`CFBundleShortVersionString`을 1.0.0으로)
- Create: `docs/superpowers/plans/2027-01-01-portrait-mode.md`

- [x] **Step 1: `CHANGELOG.md`를 쓴다**

형식은 Keep a Changelog 1.1.0이다. 버전 번호의 원본은 `Info.plist`다.

- [x] **Step 2: 검증 — 빌드하고 테스트한다**

```bash
swift test
scripts/build-app.sh
```

진행 상황 (2027-01-01): 테스트 19개가 통과한다. 번들의 버전은 1.0.0이다.

- [x] **Step 3: Commit과 태그**

```bash
git add docs
git commit -m "docs: add portrait mode implementation plan"
git add CHANGELOG.md Resources/Info.plist
git commit -m "chore: release 1.0.0"
git tag -a v1.0.0 -m "v1.0.0"
```

---

### Phase 1 검증

- [x] V1: `swift test`가 통과한다.
- [x] V2: 세로 모드를 켜면 세로 화면과 출력 창이 Task 1-6 Step 3의 좌표에 생긴다.
- [x] V3: 세로 모드를 끄면 가상 디스플레이가 사라지고 Sidecar 화면이 원래 좌표로 돌아온다.
- [x] V4: 화면 기록 권한을 허용한 뒤 아이패드에 회전된 화면이 보인다.
- [ ] V5: 커서가 Sidecar 화면으로 넘어가지 않는다. 사용자가 확인한다.
- [ ] V6: 지연이 쓸 만한 수준이다. 사용자가 판단한다.
- [ ] V7: 설정 창의 스위치로 세로 모드를 켜고 끌 수 있다. 사용자가 확인한다.
- [ ] V8: 회전 방향을 바꾸면 화면이 반대로 돈다. 사용자가 확인한다.
- [x] V9: 커서 속도 배율을 올리면 세로 화면 위의 커서가 자연스럽게 빨라진다. 사용자가 확인한다.

---

## Phase 2: 서명, 입력 전달, 복구 (진행 중)

### Task 2-1: 자체 서명 인증서로 서명

**Files:**
- Create: `scripts/create-signing-cert.sh`
- Modify: `scripts/build-app.sh`
- Modify: `CHANGELOG.md`

**Interfaces:** 인증서 이름 `Sidecar Pivot Local Signing`. 두 스크립트가 이 이름으로 인증서를 찾는다.

- [x] **Step 1: 인증서 생성 스크립트를 쓴다**

스크립트는 RSA 2048비트 키와 유효 기간 10년의 인증서를 만든다. 인증서의 확장은 `CA:false`, `digitalSignature`, `codeSigning`이다. 스크립트는 키와 인증서를 로그인 키체인에 넣고 `codesign`을 키의 허용 프로그램으로 등록한다. 개인 키 파일은 임시 폴더에만 두고 끝나면 지운다. 인증서가 이미 있으면 아무것도 하지 않는다.

- [x] **Step 2: 인증서를 만든다**

```bash
scripts/create-signing-cert.sh
```

기대 출력: `인증서를 만들었다: Sidecar Pivot Local Signing`

- [x] **Step 3: 빌드 스크립트를 고친다**

`security find-identity -p codesigning`의 출력에 인증서 이름이 있으면 그 인증서로 서명한다. 없으면 ad-hoc 서명하고 인증서 생성 스크립트를 안내한다.

- [x] **Step 4: 검증 — 두 번 빌드해 요구 조건을 비교한다**

```bash
scripts/build-app.sh
codesign -d -r- build/SidecarPivot.app
```

기대 출력: 두 빌드 모두 `identifier "io.github.tylee-yeonge.sidecar-pivot" and certificate leaf = H"..."`이고 값이 같다.

진행 상황 (2027-01-01): 두 빌드의 요구 조건이 같다. 코드 해시가 다른 별도 실행 파일을 같은 인증서로 서명해도 요구 조건의 인증서 부분이 같다. 서명 단계에서 macOS가 키체인 접근을 묻는 창을 띄울 수 있다. 빌드는 그 결정을 기다린다.

- [x] **Step 5: 검증 — 권한이 유지되는지 확인한다**

화면 기록 권한을 허용한다. 코드 해시가 다른 빌드를 같은 인증서로 서명하고 실행한다. 권한 안내 없이 세로 모드가 켜지면 통과다.

진행 상황 (2027-01-01): 번들의 빌드 번호를 바꿔 코드 해시가 다른 빌드를 만들었다. 이 빌드를 실행하니 권한 안내 없이 캡처가 시작됐다.

- [x] **Step 6: Commit**

```bash
git add scripts CHANGELOG.md docs
git commit -m "build: sign with a self-signed certificate when available"
```

### Task 2-2: 이전 상태 복원

**Files:**
- Create: `Sources/PivotCore/LaunchPolicy.swift`
- Create: `Tests/PivotCoreTests/LaunchPolicyTests.swift`
- Modify: `Sources/SidecarPivot/AppDelegate.swift`
- Modify: `Sources/SidecarPivot/SettingsPanel.swift`
- Modify: `CHANGELOG.md`

**Interfaces:**
- `LaunchPolicy.action(enableRequested:restoreOnLaunch:wasEnabled:) -> LaunchAction` (`startRequested`, `startRestored`, `stayIdle`)
- `UserDefaults` 키 `pivotEnabled`는 사용자가 마지막으로 정한 켜짐 여부다. 기본값은 false다.
- `UserDefaults` 키 `restoreOnLaunch`는 실행할 때 이전 상태로 시작할지 여부다. 기본값은 true다.

- [x] **Step 1: 실패하는 테스트를 쓴다**

| 실행 인자 `--enable` | 복원 설정 | 마지막 상태 | 기대 결과 |
|---|---|---|---|
| 있음 | 꺼짐 | 꺼짐 | `startRequested` |
| 없음 | 켜짐 | 켜짐 | `startRestored` |
| 없음 | 켜짐 | 꺼짐 | `stayIdle` |
| 없음 | 꺼짐 | 켜짐 | `stayIdle` |

- [x] **Step 2: 판단 규칙과 저장을 구현한다**

앱은 설정 창의 스위치로 세로 모드를 전환한 뒤에만 `pivotEnabled`를 저장한다. Sidecar 연결이 끊겨 꺼진 경우, 실행 인자로 켠 경우, 앱을 종료한 경우에는 저장하지 않는다. 복원 중에 Sidecar가 없으면 오류 창을 띄우지 않는다. 복원이 다른 이유로 실패하면 오류 창을 띄운다. 복원이 실패해도 저장된 상태는 바꾸지 않는다.

- [x] **Step 3: 검증 — 테스트를 통과시킨다**

진행 상황 (2027-01-01): 테스트 23개가 통과한다.

- [x] **Step 4: 검증 — 실행 동작을 확인한다**

| 저장된 상태 | 기대 결과 |
|---|---|
| 없음 | 창이 뜨지 않는다. 세로 모드는 켜지지 않는다 |
| 마지막 상태 켜짐, 복원 설정 꺼짐 | 창이 뜨지 않는다. 세로 모드는 켜지지 않는다 |
| 마지막 상태 켜짐, 복원 설정 켜짐 | 세로 모드가 켜진다. 로그에 `restoring previous state`가 남는다 |

진행 상황 (2027-01-01): 첫째 경우는 저장된 상태가 없는 앱 사본으로 확인했다. 창이 뜨지 않았다. 둘째 경우는 실행해 보지 않았다. 단위 테스트는 둘째 경우가 첫째 경우와 같은 `stayIdle`임을 확인한다. 셋째 경우는 세로 모드를 켠 뒤 앱을 다시 실행해 확인했다. 로그에 `restoring previous state`가 남고 2초 안에 캡처가 시작됐다.

- [x] **Step 5: Commit**

```bash
git commit -m "feat: restore the previous portrait mode state on launch"
```

### Task 2-3: 커서가 밀려나고 끊기는 문제 수정

**Files:**
- Modify: `Sources/PivotCore/CursorGain.swift`
- Create: `Tests/PivotCoreTests/CursorBoostTests.swift`
- Modify: `Sources/SidecarPivot/CursorBooster.swift`

**Interfaces:** `CursorBoost.step(current:gain:virtual:others:) -> CGPoint?`. 직전 위치와 아직 보내지 못한 이동량을 기억하는 값 타입이다.

- [x] **Step 1: 재현 테스트를 쓴다**

| 테스트 | 입력 | 기대 결과 |
|---|---|---|
| 정수 좌표 | (2400, 900)에서 (2400.3, 900.7), 배율 2 | (2401, 901) |
| 저절로 흐르지 않음 | 보정 뒤 같은 정수 좌표를 20번 다시 읽음 | 매번 nil |
| 총 이동 거리 | 0.3포인트씩 100번 이동, 배율 2 | 60포인트, 오차 1포인트 이내 |
| 화면 끝 | (2925.2, 1640.2)에서 (2930.4, 1646.4), 배율 3 | (2930, 1646) |

- [x] **Step 2: `CursorBoost`를 구현한다**

`step`은 `boostedPoint`가 돌려준 좌표에 넘겨 둔 이동량을 더하고 반올림한다. 반올림한 좌표가 어느 화면에도 없으면 세로 화면 안쪽으로 끌어온다. 반올림으로 버린 양은 다음 호출로 넘긴다. 세로 화면 밖으로 나가거나 순간 이동이면 넘겨 둔 양을 버린다.

- [x] **Step 3: 커서를 옮긴 뒤의 입력 멈춤을 없앤다**

macOS는 프로그램이 커서를 옮기면 그 뒤 0.25초 동안 마우스 입력을 무시한다. `CursorBooster`는 만들어질 때 이벤트 소스 두 상태(`hidSystemState`, `combinedSessionState`)의 입력 억제 시간을 0으로 맞춘다. 같은 설정의 옛 전역 함수 `CGSetLocalEventsSuppressionInterval`도 이름으로 찾아 0으로 부른다. `CGAssociateMouseAndMouseCursorPosition`은 앱이 맨 앞에 나와 있을 때만 이 멈춤을 없애므로, 메뉴바 앱에서는 그것만으로 부족하다.

- [x] **Step 4: 검증 — 테스트를 통과시키고 실제 마우스로 확인한다**

진행 상황 (2027-01-01): 테스트가 통과한다. 프로그램으로 커서를 움직인 시험에서는 커서가 세로 화면 안으로 들어가 머문다. Step 3을 넣기 전의 빌드를 찍은 화면 녹화(17초)에서는 커서가 한 번 움직인 뒤 250밀리초 멈추는 구간이 44번 나왔다. Step 3을 넣은 빌드에서는 커서가 끊기지 않고 움직인다. 사용자가 확인했다.

- [x] **Step 5: Commit**

```bash
git commit -m "fix: stop the cursor from drifting and stalling on the portrait display"
```

---

### Task 2-4: 커서 속도 자동 맞춤

**Files:**
- Modify: `Sources/PivotCore/CursorGain.swift`
- Modify: `Tests/PivotCoreTests/CursorGainTests.swift`
- Modify: `Sources/SidecarPivot/DisplayControl.swift`
- Modify: `Sources/SidecarPivot/VirtualDisplay.swift`
- Modify: `Sources/SidecarPivot/AppDelegate.swift`
- Modify: `Sources/SidecarPivot/SettingsPanel.swift`

**Interfaces:**
- `PivotGeometry.automaticCursorGain(referencePointsPerMillimeter:) -> CGFloat`
- `DisplayControl.mainPointsPerMillimeter() -> CGFloat`
- `UserDefaults` 키 `cursorGainAutomatic`. 기본값은 true다.

- [x] **Step 1: 실패하는 테스트를 쓴다**

| 메인 화면의 밀도(포인트/mm) | 기대 배율 |
|---|---|
| 2.8 | 1.856 |
| 0 (크기를 모름) | 1 |
| 10 | 1 |
| 0.5 | 4 |

- [x] **Step 2: 계산과 화면 밀도 읽기를 구현한다**

`mainPointsPerMillimeter`는 메인 화면과 그 화면을 미러링하는 화면 가운데 가장 큰 밀도를 돌려준다. 메인 화면이 Sidecar 화면이거나 이 앱의 가상 디스플레이면 0을 돌려준다. 앱은 화면 구성이 바뀔 때마다 배율을 다시 계산한다.

- [x] **Step 3: 설정 창에 "자동" 체크박스를 둔다**

슬라이더는 자동일 때도 켜져 있다. 자동일 때는 계산된 배율을 슬라이더의 위치와 옆의 글자로 보인다. 슬라이더를 움직이면 자동이 꺼지고 직접 정한 배율을 쓴다. 슬라이더에는 눈금이 없고, 값은 0.25 단위로 맞춘다. 꺼진 슬라이더는 흰 바탕에서 거의 보이지 않는다.

- [ ] **Step 4: 검증 — 테스트를 통과시키고 체감을 확인한다**

진행 상황 (2027-01-01): 테스트가 통과한다. 예시 구성(메인 화면 2.8포인트/mm)에서 배율은 1.86이다. 사용자는 이 배율에서 커서가 끊기지 않고 잘 움직인다고 확인했다. 두 화면의 속도가 같게 느껴지는지는 따로 확인받지 않았다.

- [x] **Step 5: Commit**

```bash
git commit -m "feat: match cursor speed to the main display automatically"
```

---

### Task 2-5: DMG와 GitHub 릴리스

**Files:**
- Create: `scripts/make-dmg.sh`
- Create: `scripts/release-notes.sh`
- Create: `.github/workflows/release.yml`
- Modify: `CHANGELOG.md`

**Interfaces:**
- 태그 이름은 `v<버전>`이다.
- DMG 파일 이름은 `SidecarPivot-macOS-arm64.dmg`다. 버전이 바뀌어도 이름은 같다.
- 릴리스 제목은 `Sidecar Pivot v<버전>`이다.
- 릴리스 본문의 구역은 `What's New in v<버전>`, `Download`, `Install`이다.

- [x] **Step 1: DMG 스크립트를 쓴다**

스크립트는 앱을 빌드하고, 실행 파일이 arm64인지 확인한다. 그다음 앱과 Applications 폴더 바로가기를 임시 폴더에 모아 압축된 읽기 전용 이미지를 만든다. 마지막에 `hdiutil verify`로 이미지를 검사한다. 볼륨 이름은 `Sidecar Pivot`이다.

- [x] **Step 2: 릴리스 노트 스크립트를 쓴다**

스크립트는 `CHANGELOG.md`에서 주어진 버전의 항목을 뽑아 `What's New` 구역으로 쓴다. 그 뒤에 DMG 파일 이름을 적은 `Download` 구역과 설치 순서를 적은 `Install` 구역을 붙인다. 항목이 없으면 실패한다.

- [x] **Step 3: 워크플로를 쓴다**

| 실행 조건 | 동작 |
|---|---|
| `v*` 태그 푸시 | 릴리스가 없으면 `CHANGELOG.md`의 항목으로 릴리스를 만들고 DMG를 첨부한다 |
| GitHub에서 릴리스 게시 | 그 릴리스에 DMG를 첨부한다 |
| 수동 실행, 태그 입력 | 그 태그의 릴리스에 DMG를 첨부한다. 원격에 없는 태그는 만들지 않는다 |
| 수동 실행, 태그 비움 | 빌드만 하고 결과물을 실행 기록에 남긴다 |

단계의 순서는 체크아웃, 도구 버전 출력, 태그와 `Info.plist` 버전 비교, 테스트, 서명 인증서 가져오기, DMG 생성, 서명 확인, 결과물 업로드, 릴리스 첨부다. 태그와 버전이 다르면 멈춘다. 같은 태그의 실행은 차례로 돈다. 실행기는 Apple Silicon이다.

서명 인증서는 비밀값 `SIGNING_CERTIFICATE_P12_BASE64`와 `SIGNING_CERTIFICATE_PASSWORD`에서 온다. 워크플로는 인증서를 임시 키체인에 넣고 키체인 검색 목록의 맨 앞에 둔다. 태그가 있는 실행에서 비밀값이 없거나 앱이 인증서로 서명되지 않았으면 멈춘다.

- [x] **Step 4: 검증 — DMG를 만들어 내용을 확인한다**

```bash
scripts/make-dmg.sh
scripts/release-notes.sh 1.0.0
```

진행 상황 (2027-01-01): 실행 파일은 arm64다. 이미지의 체크섬이 유효하다. 이미지 안에 앱과 Applications 폴더 바로가기가 있고, 앱의 서명이 유효하다. 릴리스 노트 스크립트는 1.0.0 항목을 세 구역으로 출력하고, 없는 버전에서는 실패한다. 인증서 가져오기 절차는 임시 키체인으로 흉내 냈다. 내보낸 인증서 파일만으로 허락 창 없이 서명되고, 서명의 인증서가 로컬 빌드와 같다. 워크플로 파일은 YAML 문법과 단계별 셸 문법만 확인했다.

- [x] **Step 5: 검증 — 태그를 푸시해 릴리스가 생기는지 확인한다**

진행 상황 (2027-01-01): 태그 `v1.1.0`을 푸시하니 워크플로의 모든 단계가 성공했다. 릴리스가 만들어지고 DMG가 첨부됐다.

- [x] **Step 6: Commit**

```bash
git commit -m "ci: build a disk image and publish a GitHub release on tag push"
git commit -m "ci: attach the disk image to published releases"
git commit -m "ci: sign release builds with the project certificate"
```

### Task 2-6: README와 1.1.0 릴리스

**Files:**
- Create: `README.md`
- Modify: `CHANGELOG.md`
- Modify: `Resources/Info.plist` (`CFBundleShortVersionString`을 1.1.0으로)

- [x] **Step 1: `README.md`를 쓴다**

칸의 순서는 한 줄 요약, 쉬운 설명, 필요한 것, 설치, 사용법, 동작 방식, 알아 둘 점, 소스에서 빌드, 릴리스, 문서다.

- [x] **Step 2: `CHANGELOG.md`의 Unreleased 항목을 1.1.0으로 옮기고 버전을 올린다**

- [x] **Step 3: 검증 — 테스트와 빌드를 실행한다**

```bash
swift test
scripts/make-dmg.sh
scripts/release-notes.sh 1.1.0
```

- [x] **Step 4: Commit**

```bash
git commit -m "docs: add a readme"
git commit -m "docs: update the plan for the release pipeline"
git commit -m "chore: release 1.1.0"
```

- [x] **Step 5: 저장소에 비밀값 두 개를 등록한다**

GitHub 저장소의 Settings, Secrets and variables, Actions에서 `SIGNING_CERTIFICATE_P12_BASE64`와 `SIGNING_CERTIFICATE_PASSWORD`를 등록한다. 사용자가 한다.

- [x] **Step 6: 태그를 푸시하고 릴리스를 확인한다**

```bash
git tag -a v1.1.0 -m "v1.1.0"
git push origin v1.1.0
```

기대 결과: 워크플로가 성공한다. GitHub 릴리스 `Sidecar Pivot v1.1.0`에 `SidecarPivot-macOS-arm64.dmg`가 붙는다.

진행 상황 (2027-01-01): 기대 결과와 같다. 인증서 가져오기와 서명 확인 단계가 성공했다. 릴리스 본문은 What's New, Download, Install 구역으로 나온다. 첨부된 DMG를 내려받아 여는 것은 확인하지 못했다.

### Task 2-7: 앱 아이콘, README 구성, 라이선스

**Files:**
- Create: `scripts/make-icon.swift`
- Create: `Resources/AppIcon.png`
- Create: `LICENSE`
- Modify: `scripts/build-app.sh`
- Modify: `Resources/Info.plist` (`CFBundleIconFile`을 `AppIcon`으로)
- Modify: `README.md`
- Modify: `CHANGELOG.md`

**Interfaces:** 앱 번들의 아이콘 파일은 `Contents/Resources/AppIcon.icns`다.

- [x] **Step 1: 아이콘 원본을 그린다**

```bash
swift scripts/make-icon.swift
```

그림은 어두운 둥근 사각형 바탕에 세 가지를 선으로 그린 것이다. 세로 태블릿은 흰 실선이다. 돌리기 전의 가로 태블릿은 세로 태블릿 밖으로 나온 부분만 옅은 점선으로 남긴다. 회전 방향은 노란 화살표 호로 나타낸다.

- [x] **Step 2: 빌드 스크립트가 icns 파일을 만들게 한다**

스크립트는 `sips`로 원본을 10개 크기로 줄이고 `iconutil`로 icns 파일 하나로 묶는다.

- [x] **Step 3: `LICENSE`를 쓴다**

MIT 라이선스다. 저작권자는 GitHub 계정 이름으로 적는다.

- [x] **Step 4: `README.md`의 구성을 바꾼다**

칸의 순서는 머리말(아이콘, 제목, 한 줄 소개, 내려받기 배지), 비교 표, 주요 기능, 알아 둘 점, 설치, 사용법, 동작 방식, 소스에서 빌드, 라이선스다.

- [x] **Step 5: 검증 — 빌드한 앱에 아이콘이 적용되는지 확인한다**

```bash
scripts/build-app.sh
```

진행 상황 (2027-01-01): 번들에 `Contents/Resources/AppIcon.icns`가 들어간다. macOS가 이 앱의 아이콘으로 새 그림을 돌려준다. 서명은 유효하다.

- [x] **Step 6: Commit**

```bash
git commit -m "feat: add an app icon"
git commit -m "docs: restructure the readme and add the MIT license"
```

### Task 2-8: 설정 메뉴와 정보 창

**Files:**
- Create: `Sources/SidecarPivot/AboutPanel.swift`
- Modify: `Sources/SidecarPivot/SettingsPanel.swift` (창 제목)
- Modify: `Sources/SidecarPivot/AppDelegate.swift`
- Modify: `Sources/PivotCore/LaunchPolicy.swift`
- Modify: `Tests/PivotCoreTests/LaunchPolicyTests.swift`
- Modify: `Resources/Info.plist` (`NSHumanReadableCopyright`, `CFBundleDevelopmentRegion`)
- Modify: `scripts/build-app.sh`
- Modify: `.github/workflows/release.yml`
- Modify: `README.md`
- Modify: `CHANGELOG.md`

**Interfaces:** `AboutPanel.show()`, `LaunchAction.stayIdle`, 메뉴 항목 "설정…"과 "Sidecar Pivot 정보"

- [x] **Step 1: 메뉴에 "설정…"과 "Sidecar Pivot 정보"를 넣는다**

메뉴 항목의 순서는 설정…, Sidecar Pivot 정보, 구분선, 종료다. 세로 모드와 회전 방향은 메뉴에 두지 않는다. "설정…"은 설정 창을 띄운다. 단축키는 Command-쉼표다.

- [x] **Step 2: 실행할 때 창을 띄우지 않는다**

`LaunchPolicy`가 `stayIdle`을 돌려주면 앱은 창을 띄우지 않는다. 복원이 실패해도 앱은 설정 창을 띄우지 않는다.

- [x] **Step 3: `AboutPanel.swift`를 쓴다**

`AboutPanel.show()`는 `orderFrontStandardAboutPanel`을 부른다. 버전은 `CFBundleShortVersionString`에서, 빌드 번호는 `CFBundleVersion`에서 읽는다. 본문은 개발자 이름, 이메일, 저장소 주소 세 줄이다. 이메일과 저장소 주소는 누르면 열린다. 저장소 주소는 `https://` 없이 보인다. 붙이면 창의 폭을 넘어 두 줄로 나뉜다. 저작권 문구는 `Info.plist`의 `NSHumanReadableCopyright`다.

`Info.plist`의 `CFBundleDevelopmentRegion`은 `ko`다. 이 값이 없으면 표준 정보 창이 버전 줄의 낱말을 영어로 보인다.

- [x] **Step 4: 빌드 번호를 번들에 넣는다**

`scripts/build-app.sh`는 `git rev-list --count HEAD`의 결과를 번들의 `CFBundleVersion`에 넣는다. git 저장소가 아니면 `Resources/Info.plist`의 값을 쓴다. 릴리스 워크플로의 체크아웃 단계는 `fetch-depth: 0`으로 전체 커밋 기록을 받는다.

- [x] **Step 5: 검증 — 테스트와 창을 확인한다**

```bash
swift test
scripts/build-app.sh
plutil -extract CFBundleVersion raw build/SidecarPivot.app/Contents/Info.plist
```

| 확인 항목 | 기대 결과 |
|---|---|
| 단위 테스트 | 30개가 통과한다 |
| 번들의 빌드 번호 | 커밋 수와 같다 |
| 저장된 상태 없이 실행 | 창이 뜨지 않는다 |
| 실행 중인 앱을 다시 실행 | 설정 창이 뜬다 |
| 정보 창 | 버전, 빌드 번호, 개발자 이름, 이메일, 저장소 주소, 저작권이 보인다 |
| 메뉴 항목 | 설정…, Sidecar Pivot 정보, 종료만 있다. 세 항목 모두 켜져 있다 |
| 메뉴의 "설정…" | 설정 창이 뜬다. 사용자가 확인한다 |
| 메뉴의 "Sidecar Pivot 정보" | 정보 창이 뜬다. 사용자가 확인한다 |

진행 상황 (2027-01-01): 테스트 30개가 통과한다. 번들의 빌드 번호는 22이고 커밋 수와 같다. 저장된 상태가 없는 앱 사본은 실행할 때 창을 띄우지 않았다. 그 사본을 다시 실행하자 설정 창이 떴고 로그에 `settings shown on reopen`이 남았다. 정보 창은 `버전 1.1.0(빌드 22)`, 개발자 이름, 이메일, 저장소 주소, 저작권 문구를 보이고 링크 두 개를 담는다. 사용자가 메뉴의 "설정…"과 "Sidecar Pivot 정보"가 창을 여는 것을 확인했다. 메뉴 항목은 `AppDelegate`를 검증용 실행 파일로 띄우고 메뉴를 코드로 열어 확인했다. 항목은 설정…, Sidecar Pivot 정보, 종료이고 모두 켜져 있다. 첫째 항목은 설정 창을 띄우고 둘째 항목은 정보 창을 띄운다.

- [x] **Step 6: Commit**

```bash
git commit -m "fix: keep the cursor speed slider usable in automatic mode"
git commit -m "feat: open settings from the menu and add an about panel"
```

### Task 2-9: 1.2.0 릴리스

**Files:**
- Modify: `CHANGELOG.md`
- Modify: `Resources/Info.plist` (`CFBundleShortVersionString`을 1.2.0으로)

- [x] **Step 1: `CHANGELOG.md`의 Unreleased 항목을 1.2.0으로 옮기고 버전을 올린다**

- [x] **Step 2: 검증 — 테스트와 빌드를 실행한다**

```bash
swift test
scripts/make-dmg.sh
scripts/release-notes.sh 1.2.0
```

- [x] **Step 3: Commit**

```bash
git commit -m "docs: update the plan for the settings menu and about panel"
git commit -m "chore: release 1.2.0"
```

- [x] **Step 4: 태그를 푸시하고 릴리스를 확인한다**

```bash
git push origin main
git tag -a v1.2.0 -m "v1.2.0"
git push origin v1.2.0
```

기대 결과: 워크플로가 성공한다. GitHub 릴리스 `Sidecar Pivot v1.2.0`에 `SidecarPivot-macOS-arm64.dmg`가 붙는다.

진행 상황 (2027-01-01): 기대 결과와 같다. 릴리스 본문은 What's New, Download, Install 구역으로 나온다. 최신 릴리스 주소는 v1.2.0을 가리킨다. 첨부된 DMG를 내려받아 여는 것은 확인하지 못했다.

### Task 2-10: 자동 업데이트

**Files:**
- Create: `Sources/SidecarPivot/AppUpdater.swift`
- Create: `scripts/make-appcast.sh`
- Create: `Package.resolved`
- Modify: `Package.swift` (Sparkle 의존성, 실행 파일의 런타임 검색 경로)
- Modify: `Sources/SidecarPivot/AppDelegate.swift`
- Modify: `Sources/SidecarPivot/SettingsPanel.swift`
- Modify: `Resources/Info.plist` (`SUFeedURL`, `SUPublicEDKey`, `SUEnableAutomaticChecks`)
- Modify: `scripts/build-app.sh`
- Modify: `.github/workflows/release.yml`
- Modify: `README.md`
- Modify: `CHANGELOG.md`

**Interfaces:**
- `AppUpdater`: `menuItem`, `automaticallyChecksForUpdates`, `checkForUpdates()`, `checkLatestVersion()`, `startUpdate()`, `status`, `onStatusChanged`
- `DirectInstallUserDriver`: `installsWithoutAsking`이 true인 동안 묻는 창을 건너뛰는 Sparkle 표준 화면
- 저장소 비밀값 `SPARKLE_PRIVATE_KEY`는 업데이트 파일을 서명하는 EdDSA 개인 키다.
- 피드 주소는 `https://github.com/tylee-yeonge/sidecar-pivot/releases/latest/download/appcast.xml`이다.
- Sparkle은 `CFBundleVersion`으로 새 버전을 판단한다. 릴리스마다 이 값이 커져야 한다.

- [x] **Step 1: Sparkle 의존성을 넣는다**

`Package.swift`에 `https://github.com/sparkle-project/Sparkle`을 넣는다. 실행 파일의 런타임 검색 경로에 `@executable_path/../Frameworks`를 더한다.

진행 상황 (2027-01-01): Command Line Tools만으로 Sparkle 2.11.2의 바이너리 패키지가 받아지고 링크된다.

- [x] **Step 2: `AppUpdater.swift`를 쓰고 메뉴와 설정 창에 연결한다**

메뉴에 "업데이트 확인…"을 넣는다. 설정 창에 "자동으로 업데이트 확인" 체크박스를 넣는다. 예약된 확인의 알림 방식은 결정 26을 따른다. 자동 확인이 꺼져 있을 때의 버튼과 결과 글자는 결정 28을 따른다.

| 상태 | 결과 글자 | "업데이트 시작" |
|---|---|---|
| 확인하기 전 | 없음 | 꺼짐 |
| 확인하는 중 | 확인하는 중… | 꺼짐 |
| 새 버전 없음 | 최신 버전입니다 | 꺼짐 |
| 새 버전 있음 | 새 버전 <버전> 있음 | 켜짐 |
| 피드를 읽지 못함 | 확인하지 못했습니다 | 꺼짐 |
| 디스크 이미지 안이나 macOS가 옮긴 임시 위치에서 실행 중 | Applications 폴더에서 실행하세요 | 꺼짐 |
| 설치하는 중 | 업데이트하는 중… | 꺼짐 |

- [x] **Step 3: 빌드 스크립트가 프레임워크를 묶고 서명하게 한다**

복사는 심볼릭 링크를 보존하는 `ditto`로 한다. 서명은 결정 27을 따른다. 프레임워크 안의 `Autoupdate`와 `Updater.app`은 Sparkle이 배포한 ad-hoc 서명을 그대로 둔다.

진행 상황 (2027-01-01): `codesign --verify --deep --strict`가 통과한다. 앱 번들의 요구 조건은 번들 식별자와 인증서로 나온다. 번들 크기는 3.0MB다.

- [x] **Step 4: 검증 — 로컬 피드로 업데이트를 설치한다**

시험용 키로 서명한 피드를 이 Mac의 HTTP 서버로 제공한다. 빌드 번호를 낮춘 앱 사본이 피드를 읽고 새 버전으로 바뀌는지 확인한다.

진행 상황 (2027-01-01): 빌드 번호 1인 사본이 실행 직후 피드를 읽고 DMG를 내려받았다. 설치 도구의 로그에 `EdDSA signature is correct for update`가 남았다. 사본을 종료하자 번들이 빌드 번호 100으로 바뀌었다. 바뀐 번들은 서명이 유효하고 격리 표시가 없으며 바로 실행된다. 두 사본은 번들 식별자를 바꾸고 ad-hoc으로 서명한 것이다. 업데이트 창에서 설치를 누르는 경로는 확인하지 못했다. 인증서로 서명한 두 릴리스 사이의 업데이트도 확인하지 못했다.

설정 창의 두 버튼이 부르는 `checkLatestVersion()`과 `startUpdate()`는 같은 피드로 확인했다. 검증용 실행 파일이 `AppUpdater`를 그대로 쓴다.

| 상황 | 결과 |
|---|---|
| 피드 서버가 꺼져 있다 | 확인하지 못했습니다 |
| 설치된 빌드 번호가 피드와 같다 | 최신 버전입니다 |
| 피드의 빌드 번호가 더 크다 | 새 버전 9.9.9 있음. 번들은 바뀌지 않는다 |
| 이어서 `startUpdate()`를 부른다 | 업데이트하는 중…. 2초 안에 번들이 새 버전으로 바뀌고 앱이 다시 실행된다 |
| 마운트한 디스크 이미지 안에서 실행한다 | Applications 폴더에서 실행하세요 |

화면의 버튼을 직접 누르는 것은 확인하지 못했다. 설정 창의 배치는 그림으로 떠서 확인했다.

- [x] **Step 5: 업데이트 서명 키를 만들고 공개 키를 `Info.plist`에 넣는다**

```bash
.build/artifacts/sparkle/Sparkle/bin/generate_keys
```

개인 키는 로그인 키체인에 남는다. 사용자가 개인 키를 저장소 비밀값 `SPARKLE_PRIVATE_KEY`로 등록한다.

진행 상황 (2027-01-01): 키를 만들었고 공개 키가 `Info.plist`에 있다. 내보낸 개인 키에서 계산한 공개 키가 `Info.plist`의 값과 같다. 비밀값 등록은 남아 있다.

- [x] **Step 6: 릴리스 워크플로가 피드를 만들어 첨부하게 한다**

`scripts/make-appcast.sh <태그>`가 `build/appcast.xml`을 만든다. 워크플로는 이 파일을 DMG와 함께 릴리스에 첨부한다. 비밀값이 없으면 릴리스를 만들지 않는다.

진행 상황 (2027-01-01): 환경 변수로 키를 넘겨 `scripts/make-appcast.sh`를 실행하니 서명이 든 피드가 나온다. 피드는 빌드 번호, 버전, 최소 macOS 14.0, arm64 요구 사항, 태그별 DMG 주소를 담는다. 워크플로에서의 실행과 키체인에서 키를 읽는 경로는 확인하지 못했다.

- [x] **Step 7: 검증 — 테스트와 빌드를 실행한다**

```bash
swift test
scripts/make-dmg.sh
codesign --verify --deep --strict build/SidecarPivot.app
```

진행 상황 (2027-01-01): 테스트 30개가 통과한다. DMG는 1.7MB다. 설정 창에 "자동으로 업데이트 확인" 체크박스가 보인다.

- [x] **Step 8: Commit**

```bash
git commit -m "feat: add automatic updates with Sparkle"
git commit -m "ci: publish a signed update feed with each release"
git commit -m "docs: describe automatic updates in the readme"
```

### Task 2-11: 1.3.0 릴리스

**Files:**
- Modify: `CHANGELOG.md`
- Modify: `Resources/Info.plist` (`CFBundleShortVersionString`을 1.3.0으로)

- [x] **Step 1: `CHANGELOG.md`의 Unreleased 항목을 1.3.0으로 옮기고 버전을 올린다**

- [x] **Step 2: 검증 — 테스트와 빌드를 실행한다**

```bash
swift test
scripts/make-dmg.sh
scripts/release-notes.sh 1.3.0
```

- [x] **Step 3: Commit**

```bash
git commit -m "docs: update the plan for automatic updates"
git commit -m "chore: release 1.3.0"
```

- [x] **Step 4: 태그를 푸시하고 릴리스를 확인한다**

```bash
git push origin main
git tag -a v1.3.0 -m "v1.3.0"
git push origin v1.3.0
```

기대 결과: 워크플로가 성공한다. GitHub 릴리스 `Sidecar Pivot v1.3.0`에 `SidecarPivot-macOS-arm64.dmg`와 `appcast.xml`이 붙는다. 피드 주소 `releases/latest/download/appcast.xml`이 1.3.0을 담은 피드를 돌려준다.

진행 상황 (2027-01-01): 기대 결과와 같다. 워크플로의 피드 생성 단계가 성공했다. 피드는 빌드 번호 34와 v1.3.0의 DMG 주소를 담는다. 릴리스의 DMG는 피드의 EdDSA 서명과 `Info.plist`의 공개 키로 검증된다. 실제 피드를 읽은 검증용 실행 파일은 빌드 번호 29에서 `새 버전 1.3.0 있음`을, 빌드 번호 34에서 `최신 버전입니다`를 보였다. 실제 피드로 새 버전을 설치하는 것은 확인하지 못했다. 다음 릴리스에서 확인한다.

### Task 2-12: 1.3.1 릴리스

**Files:**
- Modify: `Sources/SidecarPivot/AppUpdater.swift` (실행 위치 때문에 확인이 거부될 때의 상태)
- Modify: `Sources/SidecarPivot/SettingsPanel.swift` (결과 글자의 폭)
- Modify: `README.md`
- Modify: `CHANGELOG.md`
- Modify: `Resources/Info.plist` (`CFBundleShortVersionString`을 1.3.1로)

- [x] **Step 1: 실행 위치 때문에 확인이 거부되면 이유를 알린다**

Sparkle은 앱이 디스크 이미지 안이나 macOS가 옮긴 읽기 전용 임시 위치에서 실행 중이면 확인을 거부한다. 오류 코드는 `SURunningFromDiskImageError`와 `SURunningTranslocated`다. 이때 결과 글자는 "Applications 폴더에서 실행하세요"다.

- [x] **Step 2: `README.md`의 설치 안내에 처음 실행할 때의 순서를 적는다**

- [x] **Step 3: `CHANGELOG.md`의 Unreleased 항목을 1.3.1로 옮기고 버전을 올린다**

- [x] **Step 4: 검증 — 테스트와 빌드를 실행한다**

```bash
swift test
scripts/make-dmg.sh
scripts/release-notes.sh 1.3.1
```

- [x] **Step 5: Commit**

```bash
git commit -m "fix: explain a failed update check when the app runs outside Applications"
git commit -m "docs: describe the first launch in the readme"
git commit -m "docs: update the plan for the 1.3.1 release"
git commit -m "chore: release 1.3.1"
```

- [x] **Step 6: 태그를 푸시하고 릴리스를 확인한다**

```bash
git push origin main
git tag -a v1.3.1 -m "v1.3.1"
git push origin v1.3.1
```

기대 결과: 워크플로가 성공한다. GitHub 릴리스 `Sidecar Pivot v1.3.1`에 `SidecarPivot-macOS-arm64.dmg`와 `appcast.xml`이 붙는다. 1.3.0의 빌드 번호 34로 실제 피드를 읽으면 새 버전 1.3.1이 보인다.

진행 상황 (2027-01-01): 기대 결과와 같다. 피드는 빌드 번호 39와 v1.3.1의 DMG 주소를 담는다. 릴리스의 DMG는 피드의 EdDSA 서명과 `Info.plist`의 공개 키로 검증된다. 빌드 번호 34인 검증용 실행 파일은 실제 피드에서 `새 버전 1.3.1 있음`을 보였다. 설치된 1.3.0이 실제 피드로 1.3.1을 설치하는 것은 확인하지 못했다.

### Task 2-13: 완충 화면과 배치 재적용

**Files:**
- Modify: `Sources/PivotCore/PivotGeometry.swift`
- Modify: `Tests/PivotCoreTests/PivotGeometryTests.swift`
- Modify: `Sources/SidecarPivot/VirtualDisplay.swift`
- Modify: `Sources/SidecarPivot/PivotSession.swift`
- Modify: `Sources/SidecarPivot/CursorBooster.swift`
- Modify: `Sources/SidecarPivot/ViewerWindow.swift`
- Modify: `README.md`
- Modify: `CHANGELOG.md`

**Interfaces:**
- `PivotGeometry.bufferSize`는 완충 화면의 포인트 크기다.
- `PivotLayout.bufferOrigin`은 완충 화면의 왼쪽 위 좌표다.
- `PivotGeometry.layout(sidecar:main:)`은 세 화면의 원점을 돌려준다.
- `PivotGeometry.parkedLayout(virtual:sidecarSize:main:)`은 세로 화면의 현재 자리에서 나머지 두 화면의 원점을 계산한다.
- `VirtualDisplay.Role`은 `portrait`와 `buffer`다.
- `CursorBooster.start(virtualID:blockedIDs:gain:)`

- [x] **Step 1: 실패하는 테스트를 쓴다**

메인 화면은 (0, 0, 1920, 1080), Sidecar 화면은 1349x1011이다.

| Sidecar 화면의 원점 | 세로 화면 | 완충 화면 | Sidecar 화면 |
|---|---|---|---|
| (1920, 298) 메인의 오른쪽 | (1920, 298) | (2931, 1647) | (3731, 2247) |
| (-1349, 0) 메인의 왼쪽 | (-1011, 0) | (-1811, 1349) | (-3160, 1949) |
| (0, -1011) 메인의 위 | (0, -1349) | (1011, -1949) | (1811, -2960) |
| (0, 1080) 메인의 아래 | (0, 1080) | (1011, 2429) | (1811, 3029) |

완충 화면은 세로 화면과 모서리 한 점에서만 만난다. Sidecar 화면은 완충 화면과 모서리 한 점에서만 만나고 세로 화면과는 닿지 않는다.

- [x] **Step 2: 배치 계산을 구현한다**

- [x] **Step 3: 완충 화면을 만들고 커서 되돌리기를 넓힌다**

완충 화면은 1배 픽셀로 만든다. 이름은 `Sidecar Pivot Buffer`다. 완충 화면을 덮는 창을 하나 띄워 커서 진입을 감지한다. 커서 속도 보정은 커서를 완충 화면과 Sidecar 화면으로 보내지 않는다.

진행 상황 (2027-01-01): 1배 가상 디스플레이를 크기별로 만들어 봤다. 400x400, 640x480, 800x400, 600x600, 720x540, 640x600, 800x500, 700x600은 2.5초 안에 활성화되지 않았다. 800x600은 0.02초 만에 활성화됐다. 세로 화면과 800x600 완충 화면을 연달아 만들면 둘 다 활성화된다.

- [x] **Step 4: 화면 구성이 바뀌면 배치를 다시 맞춘다**

- [x] **Step 5: 검증 — 테스트를 통과시킨다**

```bash
swift test
```

진행 상황 (2027-01-01): 테스트 31개가 통과한다.

- [x] **Step 6: 검증 — 실제 화면에서 확인한다**

```bash
scripts/build-app.sh
pkill -x SidecarPivot; sleep 1; open build/SidecarPivot.app
```

| 확인 항목 | 기대 결과 |
|---|---|
| 로그의 배치 | `layout applied=true`이고 세 화면의 좌표가 계산값과 같다 |
| 완충 화면 안에 놓은 커서 | 세로 화면의 구석으로 돌아온다 |
| Sidecar 화면 안에 놓은 커서 | 세로 화면의 구석으로 돌아온다 |
| 시스템 설정에서 배치를 바꾼다 | 로그에 `layout reapplied=true`가 남고 좌표가 계산값으로 돌아온다 |
| 세로 화면의 구석으로 커서를 민다 | 커서가 아이패드의 다른 자리에 보이지 않는다. 사용자가 확인한다 |
| 세로 모드를 끈다 | 가상 디스플레이 두 개가 사라지고 Sidecar 화면이 원래 자리로 돌아온다 |

진행 상황 (2027-01-01): 같은 세션 코드를 검증용 실행 파일로 캡처 없이 켜서 확인했다. 로그에 `layout applied=true`가 남고 세로 화면 (1920, 298), 완충 화면 (2931, 1647), Sidecar 화면 (3731, 2247)로 놓였다. 완충 화면의 구석과 가운데, Sidecar 화면의 가운데에 놓은 커서는 1밀리초 안에 (2930, 1646)으로 돌아왔다. Sidecar 화면을 세로 화면의 오른쪽 변에 붙이자 로그에 `layout reapplied=true`가 남고 좌표가 계산값으로 돌아왔다. 세션을 끄자 가상 디스플레이 두 개가 사라지고 Sidecar 화면이 (1920, 298)로 돌아왔다. 

앱 번들에서 캡처와 함께 켠 결과도 같다. 로그에 `layout applied=true`와 `started`가 남았다. 완충 화면과 Sidecar 화면에 놓은 커서는 1밀리초 안에 세로 화면으로 돌아왔다. 시스템 설정에서 세로 화면의 해상도를 1280x1708로 바꾸자 앱이 완충 화면을 (3200, 2006)으로 옮겼다. 해상도를 되돌리자 (2931, 1647)로 다시 옮겼다. 이때 알림 하나에 배치를 두 번 적용한 기록이 있어, 작업을 시작하기 전에 적용 중임을 표시하도록 고쳤다. 이 수정은 실행해 보지 않았다.

리소스 사용량은 완충 화면을 넣기 전과 비교했다.

| 항목 | 완충 화면 없음 (1.3.0) | 완충 화면 있음 |
|---|---|---|
| 앱의 CPU, 화면이 거의 안 바뀔 때 | 0.5-0.6% | 0.5-0.7% |
| 앱의 CPU, 화면이 계속 바뀔 때 | 3-6% | 0.9-5.3% |
| 앱의 메모리 | 33-34MB | 44-46MB |
| 화면 서버의 CPU, 화면이 거의 안 바뀔 때 | 5.5-5.9% | 2.9-4.5% |

사용자가 실제 마우스로 세로 화면의 구석을 밀어, 커서가 Sidecar 화면으로 넘어가지 않는 것을 확인했다.

- [x] **Step 7: Commit**

Task 2-14와 같은 파일을 고치므로 두 작업을 한 커밋에 담는다.

```bash
git commit -m "feat: add a buffer display and cursor height alignment"
```

### Task 2-14: 커서 높이 보정

**Files:**
- Create: `Sources/PivotCore/EdgeAlignment.swift`
- Create: `Tests/PivotCoreTests/EdgeAlignmentTests.swift`
- Create: `Sources/SidecarPivot/CursorAligner.swift`
- Create: `Sources/SidecarPivot/CalibrationOverlay.swift`
- Modify: `Sources/SidecarPivot/CursorBooster.swift`
- Modify: `Sources/SidecarPivot/PivotSession.swift`
- Modify: `Sources/SidecarPivot/SettingsPanel.swift`
- Modify: `Sources/SidecarPivot/AppDelegate.swift`
- Modify: `README.md`
- Modify: `CHANGELOG.md`

**Interfaces:**
- `EdgeAlignment`: `mainY(forVirtualY:)`, `virtualY(forMainY:)`, `target(previous:current:deltaX:)`, `bottomAlignedOffset(...)`, `calibration(...)`
- `CalibrationOverlay`: 두 화면에 선을 띄우고 메인 화면의 선을 끌 수 있게 한다.
- `CursorAligner`: `start()`, `stop()`, `alignment`
- `CursorBooster.warp(to:)`는 커서를 옮기고 속도 보정의 상태를 지운다.
- `PivotSession.setCursorAlignment(isEnabled:offset:mainHeight:)`, `canCalibrate`, `beginCalibration(onFinish:)`
- `UserDefaults` 키 `cursorAlignmentEnabled`는 높이 보정을 쓸지 여부다. 기본값은 true다.
- `UserDefaults` 키 `iPadVerticalOffset`은 메인 화면의 위쪽 끝에서 아이패드의 위쪽 끝까지의 거리(mm)다. 값이 없으면 아래쪽 끝을 맞춘 값을 쓴다.
- `UserDefaults` 키 `mainHeightMillimeters`는 위치 맞추기로 구한 메인 화면의 실제 높이(mm)다. 값이 없으면 macOS가 보고하는 크기를 쓴다.

- [x] **Step 1: 실패하는 테스트를 쓴다**

메인 화면은 (0, 0, 1920, 1080)이고 1mm에 2.74포인트다. 세로 화면은 (1920, 298, 1011, 1349)이고 1mm에 5.197포인트다. 아이패드의 위쪽 끝은 메인 화면의 위쪽 끝보다 131mm 아래에 있다.

| 상황 | 기대 결과 |
|---|---|
| 메인 화면의 y 700에서 세로 화면으로 넘는다 | 세로 화면의 y 945로 옮긴다 |
| 세로 화면의 y 945에서 메인 화면으로 넘는다 | 메인 화면의 y 700으로 옮긴다 |
| 메인 화면의 y 320에서 넘는다. 아이패드의 위쪽 끝보다 높은 자리다 | 세로 화면의 위쪽 끝 298로 옮긴다 |
| 세로 화면의 y 1400에서 왼쪽 변에 막힌 채 왼쪽으로 민다 | 메인 화면의 오른쪽 끝, y 940으로 옮긴다 |
| 같은 자리에서 오른쪽이나 위아래로 움직인다 | 옮기지 않는다 |
| 한 화면 안에서 움직인다 | 옮기지 않는다 |
| 세로 화면의 선 635.25와 1309.75에 메인 화면의 선 536.75와 892.36을 맞춘다 | 아이패드의 위치는 131mm, 메인 화면의 밀도는 1mm에 2.74포인트로 계산된다 |

- [x] **Step 2: 높이 환산과 옮길 자리 계산을 구현한다**

- [x] **Step 3: 마우스 이동을 받아 커서를 옮긴다**

`CursorAligner`는 전역 이벤트 모니터와 로컬 이벤트 모니터로 마우스 이동을 받는다. 로컬 모니터는 이 앱의 창이 앞에 나와 있을 때 쓰인다. 커서를 옮길 때는 `CursorBooster.warp(to:)`를 쓴다. 속도 보정이 이 이동을 사용자의 이동으로 보고 더 보내지 않게 하기 위해서다.

- [x] **Step 4: 설정 창에 위치 맞추기를 넣는다**

설정 창의 "위치 맞추기…" 버튼이 `CalibrationOverlay`를 띄운다. 세로 화면에는 높이의 25%와 75% 자리에 가로선을 그린다. 메인 화면에는 세로 화면 쪽 가장자리에 끌 수 있는 가로선 두 개를 그린다. 선의 처음 자리는 지금의 설정으로 계산한 자리다. 맞추는 동안에는 커서 높이 보정을 멈춘다. "완료"를 누르면 두 쌍의 높이로 계산한 값을 저장한다.

- [x] **Step 5: 검증 — 테스트를 통과시킨다**

```bash
swift test
```

진행 상황 (2027-01-01): 테스트 48개가 통과한다. 위치 맞추기 화면은 검증용 실행 파일로 그림으로 떠서 확인했다. 선을 끄는 이벤트를 뷰에 보내면 선이 끈 자리로 간다. 둘째 선은 첫째 선에서 60포인트 아래까지만 올라간다. 안내 창은 실제 화면에 띄워 밝은 모드와 어두운 모드에서 그림으로 떠서 확인했다.

- [x] **Step 6: 검증 — 실제 화면에서 확인한다**

| 확인 항목 | 기대 결과 |
|---|---|
| 메인 화면에서 세로 화면으로 넘는다 | 커서가 같은 높이의 자리에 나타난다. 사용자가 확인한다 |
| 세로 화면에서 메인 화면으로 넘는다 | 커서가 같은 높이의 자리에 나타난다. 사용자가 확인한다 |
| 세로 화면의 아래쪽에서 메인 화면 쪽으로 민다 | 커서가 메인 화면으로 넘어간다. 사용자가 확인한다 |
| 위치 맞추기에서 메인 화면의 선을 끌어 맞추고 완료를 누른다 | 넘어가는 높이가 맞는다. 사용자가 확인한다 |

진행 상황 (2027-01-01): 앱 번들에서 확인했다. 로그에 `cursor alignment active=true`가 남는다. 커서가 경계를 넘을 때마다 `cursor aligned` 기록이 남고, 양방향 모두 계산한 자리로 옮겨졌다. 위치 맞추기 화면의 띠는 (1700, 0, 220, 1080), 세로 화면의 선을 그리는 창은 (1920, 298, 1011, 1349)에 떴다. 사용자가 선을 맞추고 완료를 누르자 로그에 `calibrated` 기록이 남았고, 아이패드의 위치와 메인 화면의 높이가 저장됐다. 앱을 다시 실행해 위치 맞추기를 열면 메인 화면의 선이 저장한 자리에서 시작한다. 앱의 CPU는 0.6-0.7%였다. 사용자가 맞춘 뒤에 넘어가는 높이가 맞는 것을 확인했다.

- [x] **Step 7: Commit**

Task 2-13 Step 7의 커밋에 함께 담는다.

### Task 2-15: 1.4.0 릴리스

**Files:**
- Modify: `README.md`
- Modify: `CHANGELOG.md`
- Modify: `Resources/Info.plist` (`CFBundleShortVersionString`을 1.4.0으로)

- [x] **Step 1: `README.md`에 커서 높이 맞춤과 완충 화면을 적는다**

- [x] **Step 2: `CHANGELOG.md`의 Unreleased 항목을 1.4.0으로 옮기고 버전을 올린다**

기능을 더했으므로 minor 버전을 올린다.

- [x] **Step 3: 검증 — 테스트와 릴리스 본문을 확인한다**

```bash
swift test
scripts/release-notes.sh 1.4.0
```

- [x] **Step 4: Commit**

```bash
git commit -m "feat: add a buffer display and cursor height alignment"
git commit -m "docs: describe cursor height alignment in the readme"
git commit -m "docs: update the plan for the 1.4.0 release"
git commit -m "chore: release 1.4.0"
```

- [x] **Step 5: 태그를 푸시하고 릴리스를 확인한다**

```bash
git push origin main
git tag -a v1.4.0 -m "v1.4.0"
git push origin v1.4.0
```

기대 결과: 워크플로가 성공한다. GitHub 릴리스 `Sidecar Pivot v1.4.0`에 `SidecarPivot-macOS-arm64.dmg`와 `appcast.xml`이 붙는다. 피드는 1.4.0의 DMG 주소를 담는다.

진행 상황 (2027-01-01): 기대 결과와 같다. 워크플로의 모든 단계가 성공했다. 피드는 빌드 번호 44와 v1.4.0의 DMG 주소를 담는다. 릴리스의 DMG는 피드의 EdDSA 서명과 `Info.plist`의 공개 키로 검증된다. DMG 안의 앱은 서명 확인을 통과하고, 지정 요구 사항이 로컬 빌드와 같다. 빌드 번호 34인 검증용 실행 파일은 실제 피드에서 `새 버전 1.4.0 있음`을 보였다. 실제 피드로 새 버전을 설치하는 것은 확인하지 못했다.

### Task 2-16: 업데이트 창의 앱 아이콘

**Files:**
- Modify: `Sources/SidecarPivot/AppDelegate.swift`
- Modify: `Sources/SidecarPivot/main.swift`
- Modify: `CHANGELOG.md`

**Interfaces:**
- `AppDelegate.registerBundleIcon()`은 번들의 icns 파일을 앱 아이콘 이름으로 등록한다. `main.swift`가 `AppDelegate`를 만들기 전에 부른다.

- [x] **Step 1: 원인을 확인한다**

증상: 1.3.1의 업데이트 창에 앱 아이콘 대신 기본 아이콘이 보였다.

| 확인한 것 | 결과 |
|---|---|
| Sparkle 2.11.2가 업데이트 창의 아이콘을 읽는 방법 | 앱 자신의 창이면 `[NSImage imageNamed:NSImageNameApplicationIcon]`을 쓴다 |
| 이 이름의 그림의 종류 | `NSISIconImageRep`이다. 그릴 때 아이콘 서비스에 그림을 요청한다 |
| 증상이 난 시각의 아이콘 서비스 로그 | 저장된 그림이 없어 새로 만들고 있었다 |
| 같은 번들로 다시 요청 | 크기 32, 64, 128포인트와 배율 1x, 2x 모두 앱 아이콘이 나온다. 증상은 다시 나지 않았다 |

- [x] **Step 2: 번들의 아이콘 파일을 앱 아이콘으로 등록한다**

- [x] **Step 3: 검증 — 등록한 그림이 쓰이는지 확인한다**

```bash
swift test
```

| 확인 항목 | 기대 결과 |
|---|---|
| 아이콘을 읽기 전에 등록한다 | 등록이 성공한다. 이름으로 읽은 그림이 파일에서 읽은 그림과 같은 객체다 |
| 아이콘을 한 번 읽은 뒤에 등록한다 | 등록이 거부된다. 이름으로 읽은 그림은 `NSISIconImageRep`이다 |
| 검증용 앱에서 실제 업데이트 창을 띄운다 | 창에 앱 아이콘이 보인다. 이름으로 읽은 그림은 `NSBitmapImageRep`이다 |

진행 상황 (2027-01-01): 세 항목 모두 기대 결과와 같다. 테스트 48개가 통과한다. 아이콘 서비스가 그림을 만드는 동안 창을 그리는 조건은 다시 만들지 못했다. 그 조건에서 기본 아이콘이 나오지 않는 것은 확인하지 못했다.

- [x] **Step 4: Commit**

```bash
git commit -m "fix: show the app icon in the update window"
```

### Task 2-17: 1.4.1 릴리스

**Files:**
- Modify: `CHANGELOG.md`
- Modify: `Resources/Info.plist` (`CFBundleShortVersionString`을 1.4.1로)

- [x] **Step 1: `CHANGELOG.md`의 Unreleased 항목을 1.4.1로 옮기고 버전을 올린다**

결함만 고쳤으므로 patch 버전을 올린다.

- [x] **Step 2: 검증 — 테스트와 릴리스 본문을 확인한다**

```bash
swift test
scripts/release-notes.sh 1.4.1
```

- [x] **Step 3: Commit**

```bash
git commit -m "docs: update the plan for the 1.4.1 release"
git commit -m "chore: release 1.4.1"
```

- [x] **Step 4: 태그를 푸시하고 릴리스를 확인한다**

```bash
git push origin main
git tag -a v1.4.1 -m "v1.4.1"
git push origin v1.4.1
```

기대 결과: 워크플로가 성공한다. GitHub 릴리스 `Sidecar Pivot v1.4.1`에 `SidecarPivot-macOS-arm64.dmg`와 `appcast.xml`이 붙는다. 피드는 1.4.1의 DMG 주소를 담는다.

진행 상황 (2027-01-01): 기대 결과와 같다. 워크플로의 모든 단계가 성공했다. 피드는 빌드 번호 48과 v1.4.1의 DMG 주소를 담는다. 릴리스의 DMG는 피드의 EdDSA 서명과 `Info.plist`의 공개 키로 검증된다. DMG 안의 앱은 서명 확인을 통과하고, 실행 파일에 아이콘을 등록하는 코드가 들어 있다. 빌드 번호 34인 검증용 실행 파일은 실제 피드에서 `새 버전 1.4.1 있음`을 보였다. 실제 피드로 새 버전을 설치하는 것은 확인하지 못했다.

### 착수 전 항목 (Draft)

Phase 1 검증 V5-V9를 통과하면 세부화한다.

- [ ] 터치와 펜슬 좌표를 회전 변환해 세로 화면으로 전달한다. 손쉬운 사용 권한이 필요하다.
- [ ] Sidecar가 다시 연결되거나 맥이 잠에서 깨면 세로 모드를 복구한다.
- [ ] 캡처부터 출력까지의 지연을 측정한다.

## Self-Review

**Spec coverage:** spec이 없다. §0의 결정 34개는 Task 1-1(결정 1, 11), Task 1-2(결정 5, 9), Task 1-3(결정 3, 6), Task 1-4(결정 4), Task 1-5(결정 7, 8), Task 1-7(결정 13), Task 1-8(결정 12), Task 1-9(결정 14), Task 2-1(결정 10), Task 2-2(결정 15), Task 2-3(결정 16, 19), Task 2-4(결정 17), Task 2-5(결정 18), Task 2-7(결정 20), Task 2-8(결정 12, 21, 22), Task 2-10(결정 23-28), Task 2-13(결정 5, 8, 29, 30), Task 2-14(결정 31-33), Task 2-16(결정 34)에 대응한다. 결정 2는 구현이 없다.

**Placeholder scan:** TBD와 TODO가 없다. 미완 항목은 체크박스로 추적한다.

**Type consistency:** `PivotLayout`의 좌표와 `boostedPoint`의 좌표는 Core Graphics 전역 좌표(왼쪽 위 원점)다. `cocoaFrame`만 AppKit 좌표(왼쪽 아래 원점)를 돌려준다. 출력 창의 프레임은 `cocoaFrame`의 결과만 쓴다.
